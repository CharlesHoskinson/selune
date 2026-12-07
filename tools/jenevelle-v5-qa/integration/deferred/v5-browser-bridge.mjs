var $reinterpret_view = new DataView(new ArrayBuffer(8));
function $i64_reinterpret_f64(a) {
  $reinterpret_view.setBigUint64(0, BigInt.asUintN(64, a), false);
  return $reinterpret_view.getFloat64(0, false);
}
function _M0TPC28internal7strconv9FloatInfo(param0, param1, param2) {
  this.mantissa_bits = param0;
  this.exponent_bits = param1;
  this.bias = param2;
}
function _M0DTPC14json4Json4Null() {}
_M0DTPC14json4Json4Null.prototype.$tag = 0;
var _M0DTPC14json4Json4Null__ = new _M0DTPC14json4Json4Null();
function _M0DTPC14json4Json4True() {}
_M0DTPC14json4Json4True.prototype.$tag = 1;
var _M0DTPC14json4Json4True__ = new _M0DTPC14json4Json4True();
function _M0DTPC14json4Json5False() {}
_M0DTPC14json4Json5False.prototype.$tag = 2;
var _M0DTPC14json4Json5False__ = new _M0DTPC14json4Json5False();
function _M0DTPC14json4Json6Number(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC14json4Json6Number.prototype.$tag = 3;
function _M0DTPC14json4Json6String(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json6String.prototype.$tag = 4;
function _M0DTPC14json4Json5Array(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json5Array.prototype.$tag = 5;
function _M0DTPC14json4Json6Object(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json6Object.prototype.$tag = 6;
function _M0TPB5ArrayGsE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(param0, param1, param2) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
}
function _M0TP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10) {
  this.profile_id = param0;
  this.backend = param1;
  this.depth_format = param2;
  this.max_lights = param3;
  this.max_ubo_bytes = param4;
  this.max_shadow_layers = param5;
  this.max_shadow_map_resolution = param6;
  this.max_shadow_bytes = param7;
  this.max_allocation_bytes = param8;
  this.importance_quant_scale = param9;
  this.retained_lighting_mode = param10;
}
function _M0TP39hoskinson9jenevelle11v5__lookdev14RationalSample(param0, param1) {
  this.num = param0;
  this.den = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material17SamplerDescriptor(param0, param1, param2, param3) {
  this.wrap_s = param0;
  this.wrap_t = param1;
  this.mag_filter = param2;
  this.min_filter = param3;
}
function _M0TP39hoskinson9jenevelle12v5__material14ExtensionFlags(param0) {
  this.bits = param0;
}
function _M0TP39hoskinson9jenevelle12v5__material14SlotIndexTable(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15) {
  this.base_color = param0;
  this.metallic_roughness = param1;
  this.normal = param2;
  this.occlusion = param3;
  this.emissive = param4;
  this.clearcoat = param5;
  this.clearcoat_roughness = param6;
  this.clearcoat_normal = param7;
  this.transmission = param8;
  this.thickness = param9;
  this.specular_factor = param10;
  this.specular_color = param11;
  this.sheen_color = param12;
  this.sheen_roughness = param13;
  this.reserved_0 = param14;
  this.reserved_1 = param15;
}
function _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.slot = param0;
  this.slot_ordinal = param1;
  this.gltf_field = param2;
  this.rgb_transfer = param3;
  this.alpha_transfer = param4;
  this.channel_mask = param5;
  this.base_encoding_flags = param6;
  this.ubo_slot_byte_offset = param7;
  this.extension_name = param8;
}
function _M0TP39hoskinson9jenevelle12v5__material19MaterialPackOptions(param0, param1, param2, param3) {
  this.enable_ssao_receiver = param0;
  this.pack_ao_in_mr_r = param1;
  this.pack_sheen_rough_in_color_a = param2;
  this.pack_specular_factor_in_color_a = param3;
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
function _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset(param0, param1) {
  this.name = param0;
  this.byte_offset = param1;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence(param0, param1, param2, param3, param4, param5) {
  this.real_gpu_device = param0;
  this.wgsl_submissions_succeeded = param1;
  this.readbacks_succeeded = param2;
  this.pbr_pass_verified = param3;
  this.shadow_pass_verified = param4;
  this.post_pass_verified = param5;
}
function _M0TP39hoskinson9jenevelle12v5__lighting16DirectionalLight(param0, param1, param2, param3, param4, param5) {
  this.stable_id = param0;
  this.color_linear = param1;
  this.intensity = param2;
  this.emission_direction = param3;
  this.casts_shadow = param4;
  this.csm_enabled = param5;
}
function _M0DTP39hoskinson9jenevelle12v5__lighting5Light11Directional(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting5Light11Directional.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle12v5__lighting5Light5Point(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting5Light5Point.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__lighting5Light4Spot(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting5Light4Spot.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle12v5__lighting5Light7Ambient(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting5Light7Ambient.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle12v5__lighting5Light10Hemisphere(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting5Light10Hemisphere.prototype.$tag = 4;
function _M0TP39hoskinson9jenevelle12v5__lighting10LightEntry(param0, param1, param2, param3) {
  this.light = param0;
  this.declared_priority = param1;
  this.importance_score = param2;
  this.enabled = param3;
}
function _M0TP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequest(param0, param1, param2, param3, param4, param5) {
  this.primitive_id = param0;
  this.alpha_mode = param1;
  this.alpha_cutoff = param2;
  this.double_sided = param3;
  this.has_transmission = param4;
  this.view_depth = param5;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidDimensions(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidDimensions.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidGeneration(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidGeneration.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25NoAdmissibleTargetProfile(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25NoAdmissibleTargetProfile.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28IncompleteFramebufferRefused(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28IncompleteFramebufferRefused.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17DuplicateHandleId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17DuplicateHandleId.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError15DuplicatePassId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError15DuplicatePassId.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError14UnresolvedRead(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError14UnresolvedRead.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError16CyclicDependency(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError16CyclicDependency.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ReadWriteFeedbackHazard(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ReadWriteFeedbackHazard.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError19PingPongAliasHazard(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError19PingPongAliasHazard.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard.prototype.$tag = 12;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnresolvedMsaaPostRead(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnresolvedMsaaPostRead.prototype.$tag = 13;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ForegroundMsaaDepthLost(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ForegroundMsaaDepthLost.prototype.$tag = 14;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource.prototype.$tag = 16;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation.prototype.$tag = 17;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard.prototype.$tag = 18;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard.prototype.$tag = 19;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20InvalidToneMapConfig(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20InvalidToneMapConfig.prototype.$tag = 20;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23DuplicateExposureHazard(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23DuplicateExposureHazard.prototype.$tag = 21;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DoubleSrgbEncodingHazard(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DoubleSrgbEncodingHazard.prototype.$tag = 22;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25MissingSrgbEncodingHazard(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25MissingSrgbEncodingHazard.prototype.$tag = 23;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch.prototype.$tag = 24;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError27DisabledOptionalPassSampled(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError27DisabledOptionalPassSampled.prototype.$tag = 25;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError35PassDescriptorTextureBudgetExceeded(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError35PassDescriptorTextureBudgetExceeded.prototype.$tag = 26;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22StaleGenerationRefused(param0, param1, param2, param3) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22StaleGenerationRefused.prototype.$tag = 27;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DimensionMismatchRefused(param0, param1, param2, param3, param4) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
  this._4 = param4;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DimensionMismatchRefused.prototype.$tag = 28;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20RetiredHandleRefused(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20RetiredHandleRefused.prototype.$tag = 29;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError26IncompleteTargetSetRefused(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError26IncompleteTargetSetRefused.prototype.$tag = 30;
function _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError21Unit15BindingConflict(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError21Unit15BindingConflict.prototype.$tag = 31;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok.prototype.$tag = 1;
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
function _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17InvalidConeAngles(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17InvalidConeAngles.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError16ZeroLengthVector(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError16ZeroLengthVector.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17DuplicateStableId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17DuplicateStableId.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError20InvalidBudgetProfile(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError20InvalidBudgetProfile.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError19InvalidRecordLength(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError19InvalidRecordLength.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17InvalidPoseSample(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17InvalidPoseSample.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError21InvalidCascadeProfile(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError21InvalidCascadeProfile.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError18MaskLengthMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError18MaskLengthMismatch.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError18ByteBudgetExceeded(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError18ByteBudgetExceeded.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError23SliceOwnershipViolation(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__lighting13LightingError23SliceOwnershipViolation.prototype.$tag = 11;
function _M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23QualifiedHardwareWebGpu() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23QualifiedHardwareWebGpu.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23QualifiedHardwareWebGpu__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23QualifiedHardwareWebGpu();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24SoftwareRendererObserved(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24SoftwareRendererObserved.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet.prototype.$tag = 2;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved.prototype.$tag = 3;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable.prototype.$tag = 4;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26MissingFallbackObservation() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26MissingFallbackObservation.prototype.$tag = 5;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26MissingFallbackObservation__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26MissingFallbackObservation();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason18EmptyAdapterVendor() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason18EmptyAdapterVendor.prototype.$tag = 6;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason18EmptyAdapterVendor__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason18EmptyAdapterVendor();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24EmptyAdapterArchitecture() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24EmptyAdapterArchitecture.prototype.$tag = 7;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24EmptyAdapterArchitecture__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24EmptyAdapterArchitecture();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason20MissingRealGpuDevice() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason20MissingRealGpuDevice.prototype.$tag = 8;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason20MissingRealGpuDevice__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason20MissingRealGpuDevice();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23NoNativeWgslSubmissions() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23NoNativeWgslSubmissions.prototype.$tag = 9;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23NoNativeWgslSubmissions__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23NoNativeWgslSubmissions();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason17NoNativeReadbacks() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason17NoNativeReadbacks.prototype.$tag = 10;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason17NoNativeReadbacks__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason17NoNativeReadbacks();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingShadedPipelinePass(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingShadedPipelinePass.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingHostGraphicsRecord() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingHostGraphicsRecord.prototype.$tag = 12;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingHostGraphicsRecord__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingHostGraphicsRecord();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28UncorroboratedGraphicsSource() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28UncorroboratedGraphicsSource.prototype.$tag = 13;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28UncorroboratedGraphicsSource__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28UncorroboratedGraphicsSource();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25ExecutionIdentityMismatch() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25ExecutionIdentityMismatch.prototype.$tag = 14;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25ExecutionIdentityMismatch__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25ExecutionIdentityMismatch();
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28IncompleteHostGraphicsRecord(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28IncompleteHostGraphicsRecord.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels.prototype.$tag = 16;
var _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels__ = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels();
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__render14RationalSample(param0, param1) {
  this.num = param0;
  this.den = param1;
}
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
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok.prototype.$tag = 1;
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
}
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
var _M0FPB20uint__to__string__js = (x, radix) => {
  return (x >>> 0).toString(radix);
};
function _M0TPB4IterGUsRPC14json4JsonEE(param0, param1) {
  this.f = param0;
  this.size_hint = param1;
}
function $make_array_len_and_init(a, b) {
  const arr = new Array(a);
  arr.fill(b);
  return arr;
}
function _M0TPB9ArrayViewGkE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function $makebytes(a, b) {
  const arr = new Uint8Array(a);
  if (b !== 0) {
    arr.fill(b);
  }
  return arr;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material9UvBindingE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGyE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGjE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGORP39hoskinson9jenevelle12v5__material9UvBindingE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB3MapGsRPC14json4JsonE(param0, param1, param2, param3, param4, param5, param6) {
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
function _M0TPB5EntryGsRPC14json4JsonE(param0, param1, param2, param3, param4, param5) {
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
function _M0TPB8MutLocalGORPB5EntryGsRPC14json4JsonEE(param0) {
  this.val = param0;
}
function _M0TPB8MutLocalGiE(param0) {
  this.val = param0;
}
var $bytes_literal$0 = new Uint8Array();
function _M0DTPC16result6ResultGuRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGuRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar.prototype.$tag = 6;
function _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof() {}
_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof.prototype.$tag = 5;
var _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__ = new _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof();
function _M0DTPC15error5Error54moonbitlang_2fcore_2fjson_2eParseError_2eInvalidNumber(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error54moonbitlang_2fcore_2fjson_2eParseError_2eInvalidNumber.prototype.$tag = 4;
function _M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eInvalidIdentEscape(param0) {
  this._0 = param0;
}
_M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eInvalidIdentEscape.prototype.$tag = 3;
function _M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey.prototype.$tag = 2;
function _M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eDepthLimitExceeded() {}
_M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eDepthLimitExceeded.prototype.$tag = 1;
function _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(param0) {
  this._0 = param0;
}
_M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGdRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGdRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok.prototype.$tag = 1;
function _M0TPC28internal7strconv6Number(param0, param1, param2, param3) {
  this.exponent = param0;
  this.mantissa = param1;
  this.negative = param2;
  this.many_digits = param3;
}
function _M0DTPC16result6ResultGdRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPC15error5ErrorE2Ok.prototype.$tag = 1;
function $i64_clz(a) {
  a = BigInt.asUintN(64, a);
  if (a === 0n) return 64;
  const hi = Number(a >> 32n);
  if (hi !== 0) {
    return Math.clz32(hi);
  }
  return 32 + Math.clz32(Number(a & 0xffffffffn));
}
function _M0TPC28internal7strconv12EiselProduct(param0, param1) {
  this.lo = param0;
  this.hi = param1;
}
function _M0TPC28internal7strconv7Decimal(param0, param1, param2, param3, param4, param5) {
  this.digits = param0;
  this.digits_num = param1;
  this.decimal_point = param2;
  this.negative = param3;
  this.truncated = param4;
  this.overflowed = param5;
}
function _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok.prototype.$tag = 1;
function $f64_convert_i64_u(a) {
  return Number(a);
}
function _M0DTPC16option6OptionGdE4None() {}
_M0DTPC16option6OptionGdE4None.prototype.$tag = 0;
var _M0DTPC16option6OptionGdE4None__ = new _M0DTPC16option6OptionGdE4None();
function _M0DTPC16option6OptionGdE4Some(param0) {
  this._0 = param0;
}
_M0DTPC16option6OptionGdE4Some.prototype.$tag = 1;
function _M0TPC14json8Position(param0, param1) {
  this.line = param0;
  this.column = param1;
}
function _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGuRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function $f64_convert_i64(a) {
  return Number(BigInt.asIntN(64, a));
}
function _M0TPC14json11LexedNumber(param0, param1) {
  this.repr = param0;
  this.value = param1;
}
function _M0TPC14json14JsonNumberScan(param0, param1, param2, param3, param4) {
  this.negative = param0;
  this.is_integer = param1;
  this.mantissa = param2;
  this.exponent = param3;
  this.many_digits = param4;
}
function _M0TPC14json12ParseContext(param0, param1, param2, param3, param4) {
  this.offset = param0;
  this.input = param1;
  this.end_offset = param2;
  this.reject_duplicate_keys = param3;
  this.preserve_number_repr = param4;
}
function _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0TPB9ArrayViewGUsRPC14json4JsonEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGRPC14json4JsonE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTPC14json11ParserStack9Outermost() {}
_M0DTPC14json11ParserStack9Outermost.prototype.$tag = 0;
var _M0DTPC14json11ParserStack9Outermost__ = new _M0DTPC14json11ParserStack9Outermost();
function _M0DTPC14json11ParserStack11InsideArray(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC14json11ParserStack11InsideArray.prototype.$tag = 1;
function _M0DTPC14json11ParserStack12InsideObject(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTPC14json11ParserStack12InsideObject.prototype.$tag = 2;
var _M0FPC28encoding4utf816encode__utf8__js = (() => {
   const encoder = new TextEncoder();
   return function(src, start, len, bom) {
     const end = start + len;
     const encoded = encoder.encode(src.slice(start, end));
     if (!bom) {
       return encoded;
     }
     const result = new Uint8Array(encoded.length + 3);
     result[0] = 0xEF;
     result[1] = 0xBB;
     result[2] = 0xBF;
     result.set(encoded, 3);
     return result;
   };
 })();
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
function $f64_reinterpret_i64(a) {
  $reinterpret_view.setFloat64(0, a, false);
  return BigInt.asUintN(64, $reinterpret_view.getBigUint64(0, false));
}
function _M0TP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile(param0, param1, param2, param3, param4, param5) {
  this.profile_id = param0;
  this.sky_color_linear = param1;
  this.ground_color_linear = param2;
  this.intensity = param3;
  this.up_axis = param4;
  this.canonical_sha256 = param5;
}
function _M0TP39hoskinson9jenevelle7v5__ibl24ActiveEnvironmentBinding(param0, param1, param2, param3, param4, param5) {
  this.mode = param0;
  this.active_key = param1;
  this.active_ticket = param2;
  this.fallback = param3;
  this.last_refusal_digest = param4;
  this.last_refusal_reason = param5;
}
function _M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError10EmptyInput() {}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError10EmptyInput.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError19EncodedSizeExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError19EncodedSizeExceeded.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15MalformedHeader(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15MalformedHeader.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17UnsupportedFormat(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17UnsupportedFormat.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError22InvalidAxisOrientation(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError22InvalidAxisOrientation.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17InvalidDimensions(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17InvalidDimensions.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError26DecodedBytesBudgetExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError26DecodedBytesBudgetExceeded.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18ArithmeticOverflow(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18ArithmeticOverflow.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17TruncatedScanline(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17TruncatedScanline.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17MalformedScanline(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17MalformedScanline.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError12TrailingData(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError12TrailingData.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18NonFiniteComponent(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18NonFiniteComponent.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15InvalidExposure(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15InvalidExposure.prototype.$tag = 12;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError12InvalidGamma(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError12InvalidGamma.prototype.$tag = 13;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14InvalidProfile(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14InvalidProfile.prototype.$tag = 14;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError13InvalidBudget(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError13InvalidBudget.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError27MipAllocationBudgetExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError27MipAllocationBudgetExceeded.prototype.$tag = 16;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError21UnsupportedCapability(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError21UnsupportedCapability.prototype.$tag = 17;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError20InvalidGenerationKey(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError20InvalidGenerationKey.prototype.$tag = 18;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15StaleGeneration(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError15StaleGeneration.prototype.$tag = 19;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14IncompleteBake(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14IncompleteBake.prototype.$tag = 20;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError20InvalidChunkManifest(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError20InvalidChunkManifest.prototype.$tag = 21;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError19ChunkDigestMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError19ChunkDigestMismatch.prototype.$tag = 22;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17ChunkSizeMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError17ChunkSizeMismatch.prototype.$tag = 23;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError27UnexpectedEagerChunkRequest(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError27UnexpectedEagerChunkRequest.prototype.$tag = 24;
function _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18ClampAuditMismatch(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError18ClampAuditMismatch.prototype.$tag = 25;
function $i32_reinterpret_f32(a) {
  $reinterpret_view.setFloat32(0, a, true);
  return $reinterpret_view.getInt32(0, true);
}
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0TPB9ArrayViewGyE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__lighting13SelectedLightE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__lighting13SelectedLight(param0, param1, param2, param3) {
  this.light = param0;
  this.declared_priority = param1;
  this.quantized_importance = param2;
  this.shadow_slot = param3;
}
function _M0TP39hoskinson9jenevelle12v5__lighting9LightList(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12) {
  this.active_generation = param0;
  this.owner_generation = param1;
  this.selected = param2;
  this.selected_ids = param3;
  this.effective_capacity = param4;
  this.visible_count = param5;
  this.culled_count = param6;
  this.overflow_count = param7;
  this.ambient_sum_linear = param8;
  this.header_bytes = param9;
  this.record_stride_bytes = param10;
  this.total_upload_bytes = param11;
  this.packed_upload = param12;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle11v5__lookdev11FixtureKindE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle11v5__lookdev24Rc4RoundTripCarryForward(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9) {
  this.criteria_version = param0;
  this.asymmetric_rig_sha256 = param1;
  this.asymmetric_rig_meta_sha256 = param2;
  this.rational_samples = param3;
  this.max_joint_pos_err_m = param4;
  this.max_joint_rot_err_rad = param5;
  this.min_silhouette_iou = param6;
  this.max_silhouette_chamfer_px = param7;
  this.max_bbox_delta_px = param8;
  this.required_negative_controls = param9;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle11v5__lookdev14RationalSampleE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material7Vec3F32(param0, param1, param2) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
}
function _M0TP39hoskinson9jenevelle12v5__material7Vec4F32(param0, param1, param2, param3) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
  this.w = param3;
}
function _M0TP39hoskinson9jenevelle12v5__material15MaterialRefusal(param0, param1, param2, param3) {
  this.kind = param0;
  this.field_path = param1;
  this.extension_name = param2;
  this.message = param3;
}
function _M0DTPC16option6OptionGOsE4None() {}
_M0DTPC16option6OptionGOsE4None.prototype.$tag = 0;
var _M0DTPC16option6OptionGOsE4None__ = new _M0DTPC16option6OptionGOsE4None();
function _M0DTPC16option6OptionGOsE4Some(param0) {
  this._0 = param0;
}
_M0DTPC16option6OptionGOsE4Some.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material10MaterialIR(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19, param20, param21, param22, param23, param24, param25, param26, param27, param28, param29) {
  this.name = param0;
  this.base_color_factor = param1;
  this.emissive_factor = param2;
  this.emissive_strength = param3;
  this.metallic_factor = param4;
  this.roughness_factor = param5;
  this.normal_scale = param6;
  this.occlusion_strength = param7;
  this.alpha_mode = param8;
  this.alpha_cutoff = param9;
  this.double_sided = param10;
  this.ior = param11;
  this.clearcoat_factor = param12;
  this.clearcoat_roughness = param13;
  this.clearcoat_normal_scale = param14;
  this.transmission_factor = param15;
  this.thickness_factor = param16;
  this.attenuation_color = param17;
  this.attenuation_distance = param18;
  this.specular_factor = param19;
  this.specular_color_factor = param20;
  this.sheen_color_factor = param21;
  this.sheen_roughness_factor = param22;
  this.extension_flags = param23;
  this.presence_flags = param24;
  this.uv_table_base = param25;
  this.slot_indices = param26;
  this.uv_bindings = param27;
  this.tangent_source = param28;
  this.degradation_notes = param29;
}
function _M0DTPC16option6OptionGfE4None() {}
_M0DTPC16option6OptionGfE4None.prototype.$tag = 0;
var _M0DTPC16option6OptionGfE4None__ = new _M0DTPC16option6OptionGfE4None();
function _M0DTPC16option6OptionGfE4Some(param0) {
  this._0 = param0;
}
_M0DTPC16option6OptionGfE4Some.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired() {}
_M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired__ = new _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired();
function _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19SuppliedGltfTangent() {}
_M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19SuppliedGltfTangent.prototype.$tag = 1;
var _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19SuppliedGltfTangent__ = new _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19SuppliedGltfTangent();
function _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19MikkTSpaceGenerated(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19MikkTSpaceGenerated.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode22NeutralTangentFallback() {}
_M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode22NeutralTangentFallback.prototype.$tag = 3;
var _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode22NeutralTangentFallback__ = new _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode22NeutralTangentFallback();
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material15DegradationNoteE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material17MaterialUboFields(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15) {
  this.row0_base_color = param0;
  this.row1_emissive_and_strength = param1;
  this.row2_pbr_factors = param2;
  this.row3_alpha_ior_trans_thick = param3;
  this.row4_attenuation = param4;
  this.row5_coat_and_specular = param5;
  this.row6_specular_color_sheen_rough = param6;
  this.row7_sheen_color_and_reserved = param7;
  this.row8_feature_flags = param8;
  this.row8_alpha_mode = param9;
  this.row8_presence_flags = param10;
  this.row8_uv_table_base = param11;
  this.slots = param12;
  this.row13_reserved = param13;
  this.row14_reserved = param14;
  this.row15_reserved = param15;
}
function _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material15DegradationNote(param0, param1, param2, param3) {
  this.kind = param0;
  this.field_path = param1;
  this.extension_name = param2;
  this.detail = param3;
}
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material9UvBinding(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14) {
  this.slot = param0;
  this.uv_set = param1;
  this.texture_index = param2;
  this.sampler_index = param3;
  this.encoding_flags = param4;
  this.offset_u = param5;
  this.offset_v = param6;
  this.rotation_rad = param7;
  this.scale_u = param8;
  this.scale_v = param9;
  this.affine_row0 = param10;
  this.affine_row1 = param11;
  this.has_transform = param12;
  this.texcoord_overridden = param13;
  this.sampler = param14;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material16ParsedTextureRef(param0, param1) {
  this.sampler_index = param0;
  this.sampler = param1;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material17UvTransformParams(param0, param1, param2, param3, param4, param5) {
  this.offset_u = param0;
  this.offset_v = param1;
  this.rotation_rad = param2;
  this.scale_u = param3;
  this.scale_v = param4;
  this.texcoord_override = param5;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material23TextureSlotBindingInput(param0, param1, param2, param3, param4, param5) {
  this.slot = param0;
  this.texture_index = param1;
  this.sampler_index = param2;
  this.base_texcoord = param3;
  this.sampler = param4;
  this.transform = param5;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material23MaterialResourceContext(param0, param1, param2, param3, param4) {
  this.texture_count = param0;
  this.sampler_count = param1;
  this.available_uv_set_count = param2;
  this.has_valid_gltf_tangents = param3;
  this.normal_uv_degenerate = param4;
}
function _M0TP39hoskinson9jenevelle12v5__material23MaterialDescriptorInput(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19, param20, param21, param22, param23, param24, param25, param26, param27, param28, param29, param30, param31, param32, param33, param34, param35, param36, param37, param38, param39, param40, param41, param42, param43, param44, param45, param46, param47) {
  this.material_index = param0;
  this.name = param1;
  this.extensions_required = param2;
  this.optional_extensions = param3;
  this.malformed_known_extensions = param4;
  this.base_color_r = param5;
  this.base_color_g = param6;
  this.base_color_b = param7;
  this.base_color_a = param8;
  this.emissive_r = param9;
  this.emissive_g = param10;
  this.emissive_b = param11;
  this.emissive_strength = param12;
  this.has_emissive_strength_ext = param13;
  this.metallic_factor = param14;
  this.roughness_factor = param15;
  this.normal_scale = param16;
  this.occlusion_strength = param17;
  this.alpha_mode_raw = param18;
  this.alpha_cutoff = param19;
  this.double_sided = param20;
  this.ior = param21;
  this.has_ior_ext = param22;
  this.clearcoat_factor = param23;
  this.clearcoat_roughness = param24;
  this.clearcoat_normal_scale = param25;
  this.has_clearcoat_ext = param26;
  this.transmission_factor = param27;
  this.has_transmission_ext = param28;
  this.thickness_factor = param29;
  this.attenuation_color_r = param30;
  this.attenuation_color_g = param31;
  this.attenuation_color_b = param32;
  this.attenuation_distance = param33;
  this.has_volume_ext = param34;
  this.specular_factor = param35;
  this.specular_color_r = param36;
  this.specular_color_g = param37;
  this.specular_color_b = param38;
  this.has_specular_ext = param39;
  this.sheen_color_r = param40;
  this.sheen_color_g = param41;
  this.sheen_color_b = param42;
  this.sheen_roughness = param43;
  this.has_sheen_ext = param44;
  this.is_unlit = param45;
  this.uv_table_base = param46;
  this.texture_slots = param47;
}
function _M0TPB5ArrayGUssEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__material18MaterialVariantKey(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18) {
  this.variant_name = param0;
  this.alpha_mode = param1;
  this.double_sided = param2;
  this.is_unlit = param3;
  this.uses_transmission = param4;
  this.uses_clearcoat = param5;
  this.uses_sheen = param6;
  this.uses_specular = param7;
  this.uses_emissive_strength = param8;
  this.uses_ssao = param9;
  this.has_tangents = param10;
  this.requires_packed_ao_in_mr_r = param11;
  this.requires_packed_sheen_in_color_a = param12;
  this.requires_packed_specular_in_color_a = param13;
  this.logical_material_texture_count = param14;
  this.physical_material_unit_count = param15;
  this.abi_feature_flags = param16;
  this.presence_flags = param17;
  this.canonical_key_string = param18;
}
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__material22CompiledMaterialRecord(param0, param1, param2, param3, param4, param5) {
  this.variant_key = param0;
  this.ubo_bytes = param1;
  this.uv_table_bytes = param2;
  this.ubo_sha256 = param3;
  this.uv_table_sha256 = param4;
  this.material_digest_sha256 = param5;
}
function _M0TP39hoskinson9jenevelle10v5__postfx14ToneMapProfile(param0, param1, param2, param3, param4) {
  this.operator = param0;
  this.exposure = param1;
  this.exposure_applications = param2;
  this.working_space = param3;
  this.threejs_ref_commit = param4;
}
function _M0TP39hoskinson9jenevelle10v5__postfx21OutputEncodingProfile(param0, param1, param2, param3) {
  this.mode = param0;
  this.target_format = param1;
  this.shader_encodes_srgb = param2;
  this.srgb_encode_count = param3;
}
function _M0TP39hoskinson9jenevelle10v5__postfx12BloomProfile(param0, param1, param2, param3, param4, param5, param6) {
  this.enabled = param0;
  this.threshold_linear = param1;
  this.intensity = param2;
  this.mip_levels = param3;
  this.separable_axis_order = param4;
  this.evaluated_pre_tonemap = param5;
  this.transparent_aware_composite = param6;
}
function _M0TP39hoskinson9jenevelle10v5__postfx15PostPlanRequest(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9) {
  this.width = param0;
  this.height = param1;
  this.device_generation = param2;
  this.target_generation = param3;
  this.requested_sample_count = param4;
  this.ssao_requested = param5;
  this.bloom_profile = param6;
  this.tone_map_profile = param7;
  this.sdr_aa_method = param8;
  this.has_transmissive_or_transparent = param9;
}
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRPB5ArrayGiEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGiE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14IblEnvironment() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14IblEnvironment.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14IblEnvironment__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14IblEnvironment();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16ShadowDepthArray() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16ShadowDepthArray.prototype.$tag = 1;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16ShadowDepthArray__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16ShadowDepthArray();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor.prototype.$tag = 2;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth.prototype.$tag = 3;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot.prototype.$tag = 4;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth.prototype.$tag = 5;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal.prototype.$tag = 6;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion.prototype.$tag = 7;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor.prototype.$tag = 8;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18BloomDownsampleMip(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18BloomDownsampleMip.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16BloomUpsampleMip(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16BloomUpsampleMip.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14BloomComposite() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14BloomComposite.prototype.$tag = 11;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14BloomComposite__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14BloomComposite();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13ToneMappedSdr() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13ToneMappedSdr.prototype.$tag = 12;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13ToneMappedSdr__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13ToneMappedSdr();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14SdrAntiAliased() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14SdrAntiAliased.prototype.$tag = 13;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14SdrAntiAliased__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14SdrAntiAliased();
function _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18PresentationTarget() {}
_M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18PresentationTarget.prototype.$tag = 14;
var _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18PresentationTarget__ = new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18PresentationTarget();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind12SkinAndStage() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind12SkinAndStage.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ShadowDepth() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ShadowDepth.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay.prototype.$tag = 2;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion.prototype.$tag = 3;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene.prototype.$tag = 4;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve.prototype.$tag = 5;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent.prototype.$tag = 6;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17FinalColorResolve() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17FinalColorResolve.prototype.$tag = 7;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17FinalColorResolve__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17FinalColorResolve();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind24LinearHdrBloomDownsample(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind24LinearHdrBloomDownsample.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind22LinearHdrBloomUpsample(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind22LinearHdrBloomUpsample.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23LinearHdrBloomComposite() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23LinearHdrBloomComposite.prototype.$tag = 10;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23LinearHdrBloomComposite__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23LinearHdrBloomComposite();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ToneMapping() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ToneMapping.prototype.$tag = 11;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ToneMapping__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ToneMapping();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23OptionalSdrAntiAliasing() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23OptionalSdrAntiAliasing.prototype.$tag = 12;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23OptionalSdrAntiAliasing__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23OptionalSdrAntiAliasing();
function _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind16SrgbPresentation() {}
_M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind16SrgbPresentation.prototype.$tag = 13;
var _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind16SrgbPresentation__ = new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind16SrgbPresentation();
function _M0TPB8MutLocalGbE(param0) {
  this.val = param0;
}
function _M0TP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummary(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15) {
  this.capability_supported = param0;
  this.all_reads_resolved = param1;
  this.acyclic = param2;
  this.no_read_write_feedback = param3;
  this.distinct_write_attachments = param4;
  this.opaque_resolved_before_foreground = param5;
  this.foreground_preserves_msaa_depth = param6;
  this.final_resolved_before_post = param7;
  this.ssao_uses_single_sample_replay_only = param8;
  this.bloom_pre_tonemap_linear = param9;
  this.exposure_applied_once = param10;
  this.srgb_encoded_once = param11;
  this.optional_decisions_consistent = param12;
  this.all_handles_current_generation = param13;
  this.pass_count = param14;
  this.handle_count = param15;
}
function _M0TPB8MutLocalGORP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE(param0) {
  this.val = param0;
}
function _M0TP39hoskinson9jenevelle10v5__postfx22BackendCapabilityProbe(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.backend = param0;
  this.hdr_probe = param1;
  this.ldr_probe = param2;
  this.single_sample_depth_sampling = param3;
  this.depth_attachment_complete = param4;
  this.max_pass_descriptor_textures = param5;
  this.presentation_format = param6;
  this.reduced_feature_profile = param7;
  this.has_visible_checkpoint = param8;
}
function _M0TP39hoskinson9jenevelle10v5__postfx21FormatCapabilityProbe(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.format = param0;
  this.pixel_type_half_float = param1;
  this.texture_format_supported = param2;
  this.color_renderable = param3;
  this.blending_supported = param4;
  this.linear_filtering_supported = param5;
  this.msaa_resolve_supported = param6;
  this.framebuffer_complete = param7;
  this.supported_sample_counts = param8;
}
function _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11) {
  this.kind = param0;
  this.backend = param1;
  this.color_format = param2;
  this.depth_format = param3;
  this.presentation_format = param4;
  this.sample_count = param5;
  this.hdr_enabled = param6;
  this.msaa_enabled = param7;
  this.manual_bilinear_required = param8;
  this.degradation_reasons = param9;
  this.disabled_hdr_effects = param10;
  this.preserves_visible_checkpoint = param11;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx20OptionalPassDecisionE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(param0, param1, param2, param3, param4, param5) {
  this.pass_kind = param0;
  this.requested = param1;
  this.state = param2;
  this.reason_code = param3;
  this.required_capabilities = param4;
  this.bound_handles = param5;
}
function _M0TP39hoskinson9jenevelle10v5__postfx16AttachmentHandle(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11) {
  this.handle_id = param0;
  this.name = param1;
  this.role = param2;
  this.format = param3;
  this.color_domain = param4;
  this.sample_count = param5;
  this.width = param6;
  this.height = param7;
  this.device_generation = param8;
  this.target_generation = param9;
  this.lifecycle = param10;
  this.is_external_upstream = param11;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__postfx8PostPlan(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12) {
  this.schema_version = param0;
  this.backend = param1;
  this.profile = param2;
  this.width = param3;
  this.height = param4;
  this.device_generation = param5;
  this.target_generation = param6;
  this.handles = param7;
  this.passes = param8;
  this.optional_decisions = param9;
  this.bloom_profile = param10;
  this.tone_map_profile = param11;
  this.output_encoding = param12;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16AttachmentHandleE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx12PostPassNodeE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13) {
  this.pass_id = param0;
  this.kind = param1;
  this.reads = param2;
  this.writes = param3;
  this.resolve_source = param4;
  this.resolve_target = param5;
  this.preserves_msaa_color = param6;
  this.preserves_msaa_depth = param7;
  this.depth_test_enabled = param8;
  this.depth_write_enabled = param9;
  this.alpha_blend_depth_write_disabled = param10;
  this.uses_msaa_depth_blit = param11;
  this.ssao_indirect_only = param12;
  this.descriptor_texture_count = param13;
}
function _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(param0, param1, param2, param3, param4) {
  this.backend = param0;
  this.max_sampled_textures_per_shader_stage = param1;
  this.max_samplers_per_shader_stage = param2;
  this.gl_max_texture_image_units = param3;
  this.null_reason = param4;
}
function _M0TP39hoskinson9jenevelle10v5__shader19FragmentUnitBinding(param0, param1, param2, param3, param4) {
  this.unit_index = param0;
  this.sampler_index = param1;
  this.role = param2;
  this.sampler_kind = param3;
  this.srgb_rgb_only = param4;
}
function _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.variant_name = param0;
  this.pass_domain = param1;
  this.logical_material_textures = param2;
  this.physical_material_units = param3;
  this.ibl_units = param4;
  this.shadow_units = param5;
  this.ssao_units = param6;
  this.opaque_snapshot_units = param7;
  this.bindings = param8;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__shader17UnitBudgetSummary(param0, param1, param2, param3, param4, param5) {
  this.variant_name = param0;
  this.texture_count = param1;
  this.sampler_count = param2;
  this.max_texture_unit_index = param3;
  this.max_sampler_unit_index = param4;
  this.unit_15_role = param5;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffsetE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__shader18ReflectedAbiLayout(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14) {
  this.material_ubo_bytes = param0;
  this.material_ubo_wgsl_group = param1;
  this.material_ubo_wgsl_binding = param2;
  this.material_ubo_glsl_point = param3;
  this.uv_entry_bytes = param4;
  this.uv_entry_stride = param5;
  this.uv_table_max_entries = param6;
  this.uv_table_wgsl_group = param7;
  this.uv_table_wgsl_binding = param8;
  this.uv_table_glsl_point = param9;
  this.light_record_bytes = param10;
  this.light_record_stride = param11;
  this.absent_slot_sentinel = param12;
  this.material_field_offsets = param13;
  this.dynamic_offset_example = param14;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation(param0, param1, param2, param3, param4, param5, param6) {
  this.has_gpu_api = param0;
  this.adapter_present = param1;
  this.is_fallback_adapter = param2;
  this.vendor = param3;
  this.architecture = param4;
  this.device = param5;
  this.description = param6;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw22DeviceGenerationHandle(param0, param1, param2, param3, param4) {
  this.generation = param0;
  this.resource_id = param1;
  this.kind = param2;
  this.canvas_id = param3;
  this.retired = param4;
}
function _M0TPB5ArrayGcE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw19QualificationResult(param0, param1, param2, param3, param4, param5) {
  this.evidence_class = param0;
  this.hardware_verdict = param1;
  this.primary_reason = param2;
  this.failed_conditions = param3;
  this.observed_adapter = param4;
  this.corroborated_graphics = param5;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError30NormalizedBrowserFieldDetected(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError30NormalizedBrowserFieldDetected.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError28VerbatimAdapterFieldMismatch(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError28VerbatimAdapterFieldMismatch.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20FallbackFlagMismatch() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20FallbackFlagMismatch.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23EvidenceUpgradeRejected(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23EvidenceUpgradeRejected.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21StaleDeviceGeneration(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21StaleDeviceGeneration.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError22RetiredHandleSubmitted(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError22RetiredHandleSubmitted.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError34SyntheticLossRejectedForNativeGate() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError34SyntheticLossRejectedForNativeGate.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError27WebGpuCanvasReusedForWebGl2(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError27WebGpuCanvasReusedForWebGl2.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError31OldWebGpuContextNotUnconfigured(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError31OldWebGpuContextNotUnconfigured.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23RecoverySnapshotDrifted(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23RecoverySnapshotDrifted.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19InvalidRationalTime(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19InvalidRationalTime.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError28MissingDisposableUserDataDir() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError28MissingDisposableUserDataDir.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError24NonDisposableUserDataDir(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError24NonDisposableUserDataDir.prototype.$tag = 12;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError31PersonalBrowserProfileForbidden(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError31PersonalBrowserProfileForbidden.prototype.$tag = 13;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError24MissingBrowserExecutable() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError24MissingBrowserExecutable.prototype.$tag = 14;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19ReceiptTreeMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19ReceiptTreeMismatch.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20ReceiptDigestMissing(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20ReceiptDigestMissing.prototype.$tag = 16;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError13DeviceNotLive() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError13DeviceNotLive.prototype.$tag = 17;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError15InvalidCanvasId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError15InvalidCanvasId.prototype.$tag = 18;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError18WrongActiveBackend(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError18WrongActiveBackend.prototype.$tag = 19;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20HandleCanvasMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20HandleCanvasMismatch.prototype.$tag = 20;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError37BufferSliceOwnershipOrOverlapRejected(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError37BufferSliceOwnershipOrOverlapRejected.prototype.$tag = 21;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21EmptySubmissionSlices() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21EmptySubmissionSlices.prototype.$tag = 22;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19BlankShadedReadback(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError19BlankShadedReadback.prototype.$tag = 23;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError25ShadedAbiSentinelMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError25ShadedAbiSentinelMismatch.prototype.$tag = 24;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23ShadedAbiLayoutMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError23ShadedAbiLayoutMismatch.prototype.$tag = 25;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError27UnqualifiedNativeSubmission(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError27UnqualifiedNativeSubmission.prototype.$tag = 26;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20CallbackKindRequired() {}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError20CallbackKindRequired.prototype.$tag = 27;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError22RecoveryContextDrifted(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError22RecoveryContextDrifted.prototype.$tag = 28;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError30InvalidWindowsDisposablePrefix(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError30InvalidWindowsDisposablePrefix.prototype.$tag = 29;
function _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21RetiredGenerationLeak(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21RetiredGenerationLeak.prototype.$tag = 30;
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
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidFrame(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidFrame.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidCount(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidCount.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError22UvEntryCountOutOfRange(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError22UvEntryCountOutOfRange.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected(param0, param1, param2, param3) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
}
_M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError14OffsetRejected(param0, param1, param2, param3, param4, param5) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
  this._4 = param4;
  this._5 = param5;
}
_M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError14OffsetRejected.prototype.$tag = 4;
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render15ArenaUploadSlotE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__render15ArenaUploadSlot(param0, param1, param2, param3, param4, param5) {
  this.kind = param0;
  this.index = param1;
  this.byte_offset = param2;
  this.record_bytes = param3;
  this.aligned_stride = param4;
  this.renderer_generation = param5;
}
function _M0TP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlan(param0, param1, param2, param3, param4, param5, param6, param7) {
  this.frame = param0;
  this.abi_descriptor_sha256 = param1;
  this.min_ubo_alignment = param2;
  this.arena_capacity_bytes = param3;
  this.material_slots = param4;
  this.uv_table_slots = param5;
  this.light_slots = param6;
  this.total_arena_bytes_used = param7;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecord(param0, param1, param2, param3, param4, param5, param6) {
  this.requirement_id = param0;
  this.candidate_tree = param1;
  this.scope = param2;
  this.verdict = param3;
  this.tier = param4;
  this.receipt_path = param5;
  this.receipt_sha256 = param6;
}
function _M0TPB9ArrayViewGUsbEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(param0, param1, param2, param3) {
  this.request = param0;
  this.observed_requirement_id = param1;
  this.expected_receipt_path = param2;
  this.rehashed_receipt_sha256 = param3;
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
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render13CoverageError19NegativePrimitiveId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render13CoverageError19NegativePrimitiveId.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__render13CoverageError20NonFiniteAlphaCutoff(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render13CoverageError20NonFiniteAlphaCutoff.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render13CoverageError21AlphaCutoffOutOfRange(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render13CoverageError21AlphaCutoffOutOfRange.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__render13CoverageError18NonFiniteViewDepth(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render13CoverageError18NonFiniteViewDepth.prototype.$tag = 3;
function _M0TP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicy(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10) {
  this.primitive_id = param0;
  this.alpha_mode = param1;
  this.pass_bucket = param2;
  this.depth_test = param3;
  this.depth_write = param4;
  this.cull_mode = param5;
  this.flip_backface_normal_and_tangent = param6;
  this.discard_below_cutoff = param7;
  this.alpha_cutoff = param8;
  this.blend_path = param9;
  this.view_depth = param10;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__render27RuntimeExecutionObservation(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12) {
  this.execution_id = param0;
  this.webgpu_adapter_present = param1;
  this.webgpu_is_fallback_adapter = param2;
  this.webgpu_vendor = param3;
  this.webgpu_architecture = param4;
  this.webgpu_device = param5;
  this.webgpu_description = param6;
  this.webgpu_native_submit_verified = param7;
  this.webgl2_context_acquired = param8;
  this.webgl2_live_pixels_verified = param9;
  this.webgl2_renderer_string = param10;
  this.host_graphics_corroborated = param11;
  this.webgpu_explicitly_unsupported = param12;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__lighting10LightEntryE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequestE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw17WebGl2Observation(param0, param1, param2) {
  this.context_acquired = param0;
  this.live_pixels_verified = param1;
  this.renderer_string = param2;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw18HostGraphicsRecord(param0, param1, param2, param3, param4) {
  this.source = param0;
  this.execution_id = param1;
  this.gpu_model = param2;
  this.driver = param3;
  this.graphics_backend = param4;
}
function _M0TP39hoskinson9jenevelle14v5__webgpu__hw18QualificationInput(param0, param1, param2, param3, param4, param5, param6) {
  this.execution_id = param0;
  this.requested_mode = param1;
  this.adapter = param2;
  this.wgsl_execution = param3;
  this.webgl2 = param4;
  this.host_graphics = param5;
  this.webgpu_explicitly_unsupported = param6;
}
function _M0TP39hoskinson9jenevelle10v5__render20AssembledV5Candidate(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14) {
  this.frame = param0;
  this.backend_target = param1;
  this.material_digest_sha256 = param2;
  this.material_ubo_bytes = param3;
  this.abi_reflected_ok = param4;
  this.fragment_unit_count = param5;
  this.upload_arena_bytes_used = param6;
  this.selected_light_count = param7;
  this.environment_mode = param8;
  this.post_pass_count = param9;
  this.lookdev_fixture_count = param10;
  this.rc4_carry_forward_fixture = param11;
  this.hardware_evidence_class = param12;
  this.opaque_draw_count = param13;
  this.blend_draw_count = param14;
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
function _M0DTPB6ResultGssE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGssE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGssE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGssE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachmentE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
var _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger = { method_0: _M0IPB13StringBuilderPB6Logger13write__string, method_1: _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE, method_2: _M0IPB13StringBuilderPB6Logger11write__view, method_3: _M0IPB13StringBuilderPB6Logger11write__char, method_4: _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE, method_5: _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE };
var _M0FPB18double__max__value = $i64_reinterpret_f64(9218868437227405311n);
var _M0FPB18double__min__value = $i64_reinterpret_f64(18442240474082181119n);
var _M0MPB4Iter4nextN6constrS675GUsRPC14json4JsonEE = 0;
var _M0MPB4Iter4nextN6constrS676GUsRPC14json4JsonEE = 0;
var _M0MPB4Iter4IterN6constrS687GUsRPC14json4JsonEE = 0;
var _M0FPC16double14not__a__number = $i64_reinterpret_f64(9221120237041090561n);
var _M0FPC16double8infinity = $i64_reinterpret_f64(9218868437227405312n);
var _M0FPC16double13neg__infinity = $i64_reinterpret_f64(18442240474082181120n);
var _M0FPC28internal7strconv15range__err__str = "value out of range";
var _M0FPC28internal7strconv16syntax__err__str = "invalid syntax";
var _M0FPC28internal7strconv17min__19digit__int = 1000000000000000000n;
var _M0FPC28internal7strconv27eisel__lemire__pow10__table = [18054884314459144840n, 1671618768450675795n, 11284302696536965525n, 1044761730281672372n, 14105378370671206906n, 5917638181279478369n, 17631722963339008632n, 16620419763454123769n, 11019826852086880395n, 10387762352158827356n, 13774783565108600494n, 8373016921771146291n, 17218479456385750618n, 1242899115359157055n, 10761549660241094136n, 5388497965526861063n, 13451937075301367670n, 6735622456908576329n, 16814921344126709587n, 17642900107990496220n, 10509325840079193492n, 8720969558280366185n, 13136657300098991865n, 10901211947850457732n, 16420821625123739831n, 18238200953240460069n, 10263013515702337394n, 18316404623416369399n, 12828766894627921743n, 13672133742415685941n, 16035958618284902179n, 12478481159592219522n, 10022474136428063862n, 5493207715531443249n, 12528092670535079827n, 16089881681269079869n, 15660115838168849784n, 15500666083158961933n, 9787572398855531115n, 9687916301974351208n, 12234465498569413894n, 7498209359040551106n, 15293081873211767368n, 149389661945913074n, 9558176170757354605n, 93368538716195671n, 11947720213446693256n, 4728396691822632493n, 14934650266808366570n, 5910495864778290617n, 9334156416755229106n, 8305745933913819539n, 11667695520944036383n, 1158810380537498616n, 14584619401180045478n, 15283571030954036982n, 18230774251475056848n, 9881091751837770420n, 11394233907171910530n, 6175682344898606512n, 14242792383964888162n, 16942974967978033949n, 17803490479956110203n, 11955346673117766628n, 11127181549972568877n, 5166248661484910190n, 13908976937465711096n, 11069496845283525642n, 17386221171832138870n, 13836871056604407053n, 10866388232395086794n, 4036358391950366504n, 13582985290493858492n, 14268820026792733938n, 16978731613117323115n, 17836025033490917422n, 10611707258198326947n, 8841672636718129437n, 13264634072747908684n, 6440404777470273892n, 16580792590934885855n, 8050505971837842365n, 10362995369334303659n, 11949095260039733334n, 12953744211667879574n, 10324683056622278764n, 16192180264584849468n, 3682481783923072647n, 10120112665365530917n, 11524923151806696212n, 12650140831706913647n, 571095884476206553n, 15812676039633642058n, 14548927910877421904n, 9882922524771026286n, 13704765962725776594n, 12353653155963782858n, 7907585416552444934n, 15442066444954728573n, 661109733835780360n, 9651291528096705358n, 2719036592861056677n, 12064114410120881697n, 12622167777931096654n, 15080143012651102122n, 1942651667131707105n, 9425089382906938826n, 5825843310384704845n, 11781361728633673532n, 16505676174835656864n, 14726702160792091916n, 2185351144835019464n, 18408377700990114895n, 2731688931043774330n, 11505236063118821809n, 8624834609543440812n, 14381545078898527261n, 15392729280356688919n, 17976931348623159077n, 5405853545163697437n, 11235582092889474423n, 5684501474941004850n, 14044477616111843029n, 2493940825248868159n, 17555597020139803786n, 7729112049988473103n, 10972248137587377366n, 9442381049670183593n, 13715310171984221708n, 2579604275232953683n, 17144137714980277135n, 3224505344041192104n, 10715086071862673209n, 8932844867666826921n, 13393857589828341511n, 15777742103010921555n, 16742321987285426889n, 15110491610336264040n, 10463951242053391806n, 2526528228819083169n, 13079939052566739757n, 12381532322878629770n, 16349923815708424697n, 1641857348316123500n, 10218702384817765435n, 12555375888766046947n, 12773377981022206794n, 11082533842530170780n, 15966722476277758493n, 4629795266307937667n, 9979201547673599058n, 5199465050656154994n, 12474001934591998822n, 15722703350174969551n, 15592502418239998528n, 10430007150863936130n, 9745314011399999080n, 6518754469289960081n, 12181642514249998850n, 8148443086612450102n, 15227053142812498563n, 962181821410786819n, 9516908214257811601n, 16742264702877599426n, 11896135267822264502n, 7092772823314835570n, 14870169084777830627n, 18089338065998320271n, 9293855677986144142n, 8999993282035256217n, 11617319597482680178n, 2026619565689294464n, 14521649496853350222n, 11756646493966393888n, 18152061871066687778n, 5472436080603216552n, 11345038669416679861n, 8031958568804398249n, 14181298336770849826n, 14651634229432885715n, 17726622920963562283n, 9091170749936331336n, 11079139325602226427n, 3376138709496513133n, 13848924157002783033n, 18055231442152805128n, 17311155196253478792n, 8733981247408842698n, 10819471997658424245n, 5458738279630526686n, 13524339997073030306n, 11435108867965546262n, 16905424996341287883n, 5070514048102157020n, 10565890622713304927n, 863228270850154185n, 13207363278391631158n, 14914093393844856443n, 16509204097989538948n, 9419244705451294746n, 10318252561243461842n, 15110399977761835024n, 12897815701554327303n, 9664627935347517973n, 16122269626942909129n, 7469098900757009562n, 10076418516839318205n, 16197401859041600736n, 12595523146049147757n, 6411694268519837208n, 15744403932561434696n, 12626303854077184414n, 9840252457850896685n, 7891439908798240259n, 12300315572313620856n, 14475985904425188227n, 15375394465392026070n, 18094982380531485284n, 9609621540870016294n, 6697677969404790399n, 12012026926087520367n, 17595469498610763806n, 15015033657609400459n, 17382650854836066854n, 9384396036005875287n, 8558313775058847832n, 11730495045007344109n, 6086206200396171886n, 14663118806259180136n, 12219443768922602761n, 18328898507823975170n, 15274304711153253452n, 11455561567389984481n, 14158126462898171311n, 14319451959237480602n, 3862600023340550427n, 17899314949046850752n, 14051622066030463842n, 11187071843154281720n, 8782263791269039901n, 13983839803942852150n, 10977829739086299876n, 17479799754928565188n, 4498915137003099037n, 10924874846830353242n, 12035193997481712706n, 13656093558537941553n, 5820620459997365075n, 17070116948172426941n, 11887461593424094248n, 10668823092607766838n, 9735506505103752857n, 13336028865759708548n, 2946011094524915263n, 16670036082199635685n, 3682513868156144079n, 10418772551374772303n, 4607414176811284001n, 13023465689218465379n, 1147581702586717097n, 16279332111523081723n, 15269535183515560084n, 10174582569701926077n, 7237616480483531100n, 12718228212127407596n, 13658706619031801779n, 15897785265159259495n, 17073383273789752224n, 9936115790724537184n, 17588393573759676996n, 12420144738405671481n, 3538747893490044629n, 15525180923007089351n, 9035120885289943691n, 9703238076879430844n, 12564479580947296663n, 12129047596099288555n, 15705599476184120828n, 15161309495124110694n, 15020313326802763131n, 9475818434452569184n, 4776009810824339053n, 11844773043065711480n, 5970012263530423816n, 14805966303832139350n, 7462515329413029771n, 9253728939895087094n, 52386062455755702n, 11567161174868858867n, 9288854614924470436n, 14458951468586073584n, 6999382250228200141n, 18073689335732591980n, 8749227812785250177n, 11296055834832869987n, 14691639419845557168n, 14120069793541087484n, 13752863256379558556n, 17650087241926359355n, 17191079070474448196n, 11031304526203974597n, 8438581409832836170n, 13789130657754968246n, 15159912780718433117n, 17236413322193710308n, 9726518939043265588n, 10772758326371068942n, 15302446373756816800n, 13465947907963836178n, 9904685930341245193n, 16832434884954795223n, 3157485376071780683n, 10520271803096747014n, 8890957387685944783n, 13150339753870933768n, 1890324697752655170n, 16437924692338667210n, 2362905872190818963n, 10273702932711667006n, 6088502188546649756n, 12842128665889583757n, 16833999772538088003n, 16052660832361979697n, 7207441660390446292n, 10032913020226237310n, 16033866083812498692n, 12541141275282796638n, 10818960567910847557n, 15676426594103495798n, 4300328673033783639n, 9797766621314684873n, 16522763475928278486n, 12247208276643356092n, 6818396289628184396n, 15309010345804195115n, 8522995362035230495n, 9568131466127621947n, 3021029092058325107n, 11960164332659527433n, 17611344420355070096n, 14950205415824409292n, 8179122470161673908n, 9343878384890255807n, 14335323580705822000n, 11679847981112819759n, 13307468457454889596n, 14599809976391024699n, 12022649553391224092n, 18249762470488780874n, 10416625923311642211n, 11406101544055488046n, 11122077220497164286n, 14257626930069360058n, 4679224488766679549n, 17822033662586700072n, 15072402647813125244n, 11138771039116687545n, 9420251654883203278n, 13923463798895859431n, 16387000587031392001n, 17404329748619824289n, 15872064715361852097n, 10877706092887390181n, 3002511419460075705n, 13597132616109237726n, 8364825292752482535n, 16996415770136547158n, 1232659579085827361n, 10622759856335341973n, 14605470292210805812n, 13278449820419177467n, 4421779809981343554n, 16598062275523971834n, 915538744049291538n, 10373788922202482396n, 5183897733458195115n, 12967236152753102995n, 6479872166822743894n, 16209045190941378744n, 3488154190101041964n, 10130653244338361715n, 2180096368813151227n, 12663316555422952143n, 16560178516298602746n, 15829145694278690179n, 16088537126945865529n, 9893216058924181362n, 7749492695127472003n, 12366520073655226703n, 463493832054564196n, 15458150092069033378n, 14414425345350368957n, 9661343807543145861n, 13620701859271368502n, 12076679759428932327n, 3190819268807046916n, 15095849699286165408n, 17823582141290972357n, 9434906062053853380n, 11139738838306857723n, 11793632577567316725n, 13924673547883572154n, 14742040721959145907n, 3570783879572301480n, 18427550902448932383n, 18298537904747540562n, 11517219314030582739n, 18354115218108294707n, 14396524142538228424n, 18330958004207980480n, 17995655178172785531n, 4466953431550423984n, 11247284486357990957n, 486002885505321038n, 14059105607947488696n, 5219189625309039202n, 17573882009934360870n, 6523987031636299002n, 10983676256208975543n, 17912549950054850588n, 13729595320261219429n, 17779001419141175331n, 17161994150326524287n, 8388693718644305452n, 10726246343954077679n, 12160462601793772764n, 13407807929942597099n, 10588892233814828051n, 16759759912428246374n, 8624429273841147159n, 10474849945267653984n, 778582277723329070n, 13093562431584567480n, 973227847154161338n, 16366953039480709350n, 1216534808942701673n, 10229345649675443343n, 14595392310871352257n, 12786682062094304179n, 13632554370161802418n, 15983352577617880224n, 12429006944274865118n, 9989595361011175140n, 7768129340171790699n, 12486994201263968925n, 9710161675214738374n, 15608742751579961156n, 16749388112445810871n, 9755464219737475723n, 1244995533423855986n, 12194330274671844653n, 15391302472061983695n, 15242912843339805817n, 5404070034795315907n, 9526820527087378635n, 14906758817815542202n, 11908525658859223294n, 14021762503842039848n, 14885657073574029118n, 8303831092947774002n, 9303535670983768199n, 578208414664970847n, 11629419588729710248n, 14557818573613377271n, 14536774485912137810n, 18197273217016721589n, 18170968107390172263n, 13523219484416126178n, 11356855067118857664n, 15369541205401160717n, 14196068833898572081n, 765182433041899281n, 17745086042373215101n, 5568164059729762005n, 11090678776483259438n, 5785945546544795205n, 13863348470604074297n, 16455803970035769814n, 17329185588255092872n, 6734696907262548556n, 10830740992659433045n, 4209185567039092847n, 13538426240824291306n, 9873167977226253963n, 16923032801030364133n, 3118087934678041646n, 10576895500643977583n, 4254647968387469981n, 13221119375804971979n, 706623942056949572n, 16526399219756214973n, 14718337982853350677n, 10328999512347634358n, 11504804248497038125n, 12911249390434542948n, 5157633273766521849n, 16139061738043178685n, 6447041592208152311n, 10086913586276986678n, 6335244004343789146n, 12608641982846233347n, 17142427042284512241n, 15760802478557791684n, 16816347784428252397n, 9850501549098619803n, 1286845328412881940n, 12313126936373274753n, 15443614715798266137n, 15391408670466593442n, 5469460339465668959n, 9619630419041620901n, 8030098730593431003n, 12024538023802026126n, 14649309431669176658n, 15030672529752532658n, 9088264752731695015n, 9394170331095332911n, 10291851488884697288n, 11742712913869166139n, 8253128342678483706n, 14678391142336457674n, 5704724409920716729n, 18347988927920572092n, 16354277549255671720n, 11467493079950357558n, 998051431430019017n, 14334366349937946947n, 10470936326142299579n, 17917957937422433684n, 8476984389250486570n, 11198723710889021052n, 14521487280136329914n, 13998404638611276315n, 18151859100170412392n, 17498005798264095394n, 18078137856785627587n, 10936253623915059621n, 15910522178918405146n, 13670317029893824527n, 6053094668365842720n, 17087896287367280659n, 2954682317029915496n, 10679935179604550411n, 17987577512639554849n, 13349918974505688014n, 17872785872372055657n, 16687398718132110018n, 13117610303610293764n, 10429624198832568761n, 12810192458183821506n, 13037030248540710952n, 2177682517447613171n, 16296287810675888690n, 2722103146809516464n, 10185179881672430431n, 6313000485183335694n, 12731474852090538039n, 3279564588051781713n, 15914343565113172548n, 17934513790346890853n, 9946464728195732843n, 1985699082112030975n, 12433080910244666053n, 16317181907922202431n, 15541351137805832567n, 6561419329620589327n, 9713344461128645354n, 11018416108653950185n, 12141680576410806693n, 4549648098962661924n, 15177100720513508366n, 10298746142130715309n, 9485687950320942729n, 1825030320404309164n, 11857109937901178411n, 6892973918932774359n, 14821387422376473014n, 4004531380238580045n, 9263367138985295633n, 16337890167931276240n, 11579208923731619542n, 6587304654631931588n, 14474011154664524427n, 17457502855144690293n, 18092513943330655534n, 17210192550503474962n, 11307821214581659709n, 6144684325637283947n, 14134776518227074636n, 12292541425473992838n, 17668470647783843295n, 15365676781842491048n, 11042794154864902059n, 16521077016292638761n, 13803492693581127574n, 16039660251938410547n, 17254365866976409468n, 10826203278068237376n, 10783978666860255917n, 15989749085647424168n, 13479973333575319897n, 6152128301777116498n, 16849966666969149871n, 12301846395648783526n, 10531229166855718669n, 14606183024921571560n, 13164036458569648337n, 4422670725869800738n, 16455045573212060421n, 10140024425764638826n, 10284403483257537763n, 8643358275316593218n, 12855504354071922204n, 6192511825718353619n, 16069380442589902755n, 7740639782147942024n, 10043362776618689222n, 2532056854628769813n, 12554203470773361527n, 12388443105140738074n, 15692754338466701909n, 10873867862998534689n, 9807971461541688693n, 9102010423587778132n, 12259964326927110866n, 15989199047912110569n, 15324955408658888583n, 10763126773035362404n, 9578097130411805364n, 13644483260788183358n, 11972621413014756705n, 17055604075985229198n, 14965776766268445882n, 7484447039699372786n, 9353610478917778676n, 9289465418239495895n, 11692013098647223345n, 11611831772799369869n, 14615016373309029182n, 679731660717048624n, 18268770466636286477n, 10073036612751086588n, 11417981541647679048n, 8601490892183123069n, 14272476927059598810n, 10751863615228903837n, 17840596158824498513n, 4216457482181353988n, 11150372599265311570n, 14164500972431816002n, 13937965749081639463n, 8482254178684994195n, 17422457186352049329n, 5991131704928854840n, 10889035741470030830n, 15273672361649004035n, 13611294676837538538n, 9868718415206479236n, 17014118346046923173n, 3112525982153323237n, 10633823966279326983n, 4251171748059520975n, 13292279957849158729n, 702278666647013314n, 16615349947311448411n, 5489534351736154547n, 10384593717069655257n, 1125115960621402640n, 12980742146337069071n, 6018080969204141204n, 16225927682921336339n, 2910915193077788601n, 10141204801825835211n, 17960223060169475539n, 12676506002282294014n, 17838592806784456520n, 15845632502852867518n, 13074868971625794843n, 9903520314283042199n, 3560107088838733872n, 12379400392853802748n, 18285191916330581053n, 15474250491067253436n, 4409745821703674700n, 9671406556917033397n, 11979463175419572495n, 12089258196146291747n, 1139270913992301907n, 15111572745182864683n, 15259146697772541096n, 9444732965739290427n, 7231123676894144233n, 11805916207174113034n, 4427218577690292387n, 14757395258967641292n, 14757395258967641292n, 9223372036854775808n, 0n, 11529215046068469760n, 0n, 14411518807585587200n, 0n, 18014398509481984000n, 0n, 11258999068426240000n, 0n, 14073748835532800000n, 0n, 17592186044416000000n, 0n, 10995116277760000000n, 0n, 13743895347200000000n, 0n, 17179869184000000000n, 0n, 10737418240000000000n, 0n, 13421772800000000000n, 0n, 16777216000000000000n, 0n, 10485760000000000000n, 0n, 13107200000000000000n, 0n, 16384000000000000000n, 0n, 10240000000000000000n, 0n, 12800000000000000000n, 0n, 16000000000000000000n, 0n, 10000000000000000000n, 0n, 12500000000000000000n, 0n, 15625000000000000000n, 0n, 9765625000000000000n, 0n, 12207031250000000000n, 0n, 15258789062500000000n, 0n, 9536743164062500000n, 0n, 11920928955078125000n, 0n, 14901161193847656250n, 0n, 9313225746154785156n, 4611686018427387904n, 11641532182693481445n, 5764607523034234880n, 14551915228366851806n, 11817445422220181504n, 18189894035458564758n, 5548434740920451072n, 11368683772161602973n, 17302829768357445632n, 14210854715202003717n, 7793479155164643328n, 17763568394002504646n, 14353534962383192064n, 11102230246251565404n, 4359273333062107136n, 13877787807814456755n, 5449091666327633920n, 17347234759768070944n, 2199678564482154496n, 10842021724855044340n, 1374799102801346560n, 13552527156068805425n, 1718498878501683200n, 16940658945086006781n, 6759809616554491904n, 10587911840678754238n, 6530724019560251392n, 13234889800848442797n, 17386777061305090048n, 16543612251060553497n, 7898413271349198848n, 10339757656912845935n, 16465723340661719040n, 12924697071141057419n, 15970468157399760896n, 16155871338926321774n, 15351399178322313216n, 10097419586828951109n, 4982938468024057856n, 12621774483536188886n, 10840359103457460224n, 15777218104420236108n, 4327076842467049472n, 9860761315262647567n, 11927795063396681728n, 12325951644078309459n, 10298057810818464256n, 15407439555097886824n, 8260886245095692416n, 9629649721936179265n, 5163053903184807760n, 12037062152420224081n, 11065503397408397604n, 15046327690525280101n, 18443565265187884909n, 9403954806578300063n, 13833071299956122020n, 11754943508222875079n, 12679653106517764621n, 14693679385278593849n, 11237880364719817872n, 18367099231598242312n, 212292400617608628n, 11479437019748901445n, 132682750386005392n, 14349296274686126806n, 4777539456409894645n, 17936620343357658507n, 15195296357367144114n, 11210387714598536567n, 7191217214140771119n, 14012984643248170709n, 4377335499248575995n, 17516230804060213386n, 10083355392488107898n, 10947644252537633366n, 10913783138732455340n, 13684555315672041708n, 4418856886560793367n, 17105694144590052135n, 5523571108200991709n, 10691058840368782584n, 10369760970266701674n, 13363823550460978230n, 12962201212833377092n, 16704779438076222788n, 6979379479186945558n, 10440487148797639242n, 13585484211346616781n, 13050608935997049053n, 7758483227328495169n, 16313261169996311316n, 14309790052588006865n, 10195788231247694572n, 18166990819722280098n, 12744735289059618216n, 4261994450943298507n, 15930919111324522770n, 5327493063679123134n, 9956824444577826731n, 7941369183226839863n, 12446030555722283414n, 5315025460606161924n, 15557538194652854267n, 15867153862612478214n, 9723461371658033917n, 7611128154919104931n, 12154326714572542396n, 14125596212076269068n, 15192908393215677995n, 17656995265095336336n, 9495567745759798747n, 8729779031470891258n, 11869459682199748434n, 6300537770911226168n, 14836824602749685542n, 17099044250493808518n, 9273015376718553464n, 6075216638131242420n, 11591269220898191830n, 7594020797664053025n, 14489086526122739788n, 269153960225290473n, 18111358157653424735n, 336442450281613091n, 11319598848533390459n, 7127805559067090038n, 14149498560666738074n, 4298070930406474644n, 17686873200833422592n, 14595960699862869113n, 11054295750520889120n, 9122475437414293195n, 13817869688151111400n, 11403094296767866494n, 17272337110188889250n, 14253867870959833118n, 10795210693868055781n, 13520353437777283602n, 13494013367335069727n, 3065383741939440791n, 16867516709168837158n, 17666787732706464701n, 10542197943230523224n, 6430056314514152534n, 13177747429038154030n, 8037570393142690668n, 16472184286297692538n, 823590954573587527n, 10295115178936057836n, 5126430365035880108n, 12868893973670072295n, 6408037956294850135n, 16086117467087590369n, 3398361426941174765n, 10053823416929743980n, 13653190937906703988n, 12567279271162179975n, 17066488672383379985n, 15709099088952724969n, 16721424822051837077n, 9818186930595453106n, 3533361486141316317n, 12272733663244316382n, 13640073894531421205n, 15340917079055395478n, 7826720331309500698n, 9588073174409622174n, 280014188641050032n, 11985091468012027717n, 9573389772656088348n, 14981364335015034646n, 16578423234247498339n, 9363352709384396654n, 5749828502977298558n, 11704190886730495817n, 16410657665576399005n, 14630238608413119772n, 6678264026688335045n, 18287798260516399715n, 8347830033360418806n, 11429873912822749822n, 2911550761636567802n, 14287342391028437277n, 12862810488900485560n, 17859177988785546597n, 2243455055843443238n, 11161986242990966623n, 3708002419115845976n, 13952482803738708279n, 23317005467419566n, 17440603504673385348n, 13864204312116438170n, 10900377190420865842n, 17888499731927549664n, 13625471488026082303n, 13137252628054661272n, 17031839360032602879n, 11809879766640938686n, 10644899600020376799n, 14298703881791668535n, 13306124500025470999n, 13261693833812197764n, 16632655625031838749n, 11965431273837859301n, 10395409765644899218n, 9784237555362356015n, 12994262207056124023n, 3006924907348169211n, 16242827758820155028n, 17593714189467375226n, 10151767349262596893n, 1772699331562333708n, 12689709186578246116n, 6827560182880305039n, 15862136483222807645n, 8534450228600381299n, 9913835302014254778n, 7639874402088932264n, 12392294127517818473n, 326470965756389522n, 15490367659397273091n, 5019774725622874806n, 9681479787123295682n, 831516194300602802n, 12101849733904119602n, 10262767279730529310n, 15127312167380149503n, 3605087062808385830n, 9454570104612593439n, 9170708441896323000n, 11818212630765741799n, 6851699533943015846n, 14772765788457177249n, 3952938399001381903n, 9232978617785735780n, 13999801545444333449n, 11541223272232169725n, 17499751931805416812n, 14426529090290212157n, 8039631859474607303n, 18033161362862765196n, 14661225842770647033n, 11270725851789228247n, 18386638188586430203n, 14088407314736535309n, 18371611717305649850n, 17610509143420669137n, 9129456591349898601n, 11006568214637918210n, 17235125415662156385n, 13758210268297397763n, 12320534732722919674n, 17197762835371747204n, 10788982397476261688n, 10748601772107342002n, 15966486035277439363n, 13435752215134177503n, 10734735507242023396n, 16794690268917721879n, 8806733365625141341n, 10496681418073576174n, 12421737381156795194n, 13120851772591970218n, 6303799689591218185n, 16401064715739962772n, 17103121648843798539n, 10250665447337476733n, 1466078993672598279n, 12813331809171845916n, 6444284760518135752n, 16016664761464807395n, 8055355950647669691n, 10010415475915504622n, 2728754459941099604n, 12513019344894380777n, 12634315111781150314n, 15641274181117975972n, 1957835834444274180n, 9775796363198734982n, 10447019433382447170n, 12219745453998418728n, 3835402254873283155n, 15274681817498023410n, 4794252818591603944n, 9546676135936264631n, 7608094030047140369n, 11933345169920330789n, 4898431519131537557n, 14916681462400413486n, 10734725417341809851n, 9322925914000258429n, 2097517367411243253n, 11653657392500323036n, 7233582727691441970n, 14567071740625403795n, 9041978409614302462n, 18208839675781754744n, 6690786993590490174n, 11380524797363596715n, 4181741870994056359n, 14225655996704495894n, 615491320315182544n, 17782069995880619867n, 9992736187248753989n, 11113793747425387417n, 3939617107816777291n, 13892242184281734271n, 9536207403198359517n, 17365302730352167839n, 7308573235570561493n, 10853314206470104899n, 11485387299872682789n, 13566642758087631124n, 9745048106413465582n, 16958303447609538905n, 12181310133016831978n, 10598939654755961816n, 695789805494438130n, 13248674568444952270n, 869737256868047663n, 16560843210556190337n, 10310543607939835386n, 10350527006597618960n, 17973304801030866876n, 12938158758247023701n, 4019886927579031980n, 16172698447808779626n, 9636544677901177879n, 10107936529880487266n, 10634526442115624078n, 12634920662350609083n, 4069786015789754290n, 15793650827938261354n, 475546501309804958n, 9871031767461413346n, 4908902581746016003n, 12338789709326766682n, 15359500264037295811n, 15423487136658458353n, 9976003293191843956n, 9639679460411536470n, 17764217104313372233n, 12049599325514420588n, 12981899343536939483n, 15061999156893025735n, 16227374179421174354n, 9413749473058141084n, 17059637889779315827n, 11767186841322676356n, 2877803288514593168n, 14708983551653345445n, 3597254110643241460n, 18386229439566681806n, 9108253656731439729n, 11491393399729176129n, 1080972517029761926n, 14364241749661470161n, 5962901664714590312n, 17955302187076837701n, 12065313099320625794n, 11222063866923023563n, 9846663696289085073n, 14027579833653779454n, 7696643601933968437n, 17534474792067224318n, 397432465562684739n, 10959046745042015198n, 14083453346258841674n, 13698808431302518998n, 8380944645968776284n, 17123510539128148748n, 1252808770606194547n, 10702194086955092967n, 10006377518483647400n, 13377742608693866209n, 7896285879677171346n, 16722178260867332761n, 14482043368023852087n, 10451361413042082976n, 2133748077373825698n, 13064201766302603720n, 2667185096717282123n, 16330252207878254650n, 3333981370896602653n, 10206407629923909156n, 6695424375237764562n, 12758009537404886445n, 8369280469047205703n, 15947511921756108056n, 15073286604736395033n, 9967194951097567535n, 9420804127960246895n, 12458993688871959419n, 7164319141522920715n, 15573742111089949274n, 4343712908476262990n, 9733588819431218296n, 7326506586225052273n, 12166986024289022870n, 9158133232781315341n, 15208732530361278588n, 2224294504121868368n, 9505457831475799117n, 10613556101930943538n, 11881822289344748896n, 17878631145841067327n, 14852277861680936121n, 3901544858591782542n, 9282673663550585075n, 13967680582688333849n, 11603342079438231344n, 12847914709933029407n, 14504177599297789180n, 16059893387416286759n, 18130221999122236476n, 1628122660560806833n, 11331388749451397797n, 10240948699705280078n, 14164235936814247246n, 17412871893058988002n, 17705294921017809058n, 12542717829468959195n, 11065809325636130661n, 12450884661845487401n, 13832261657045163327n, 1728547772024695539n, 17290327071306454158n, 15995742770313033136n, 10806454419566533849n, 5385653213018257806n, 13508068024458167311n, 11343752534700210161n, 16885085030572709139n, 9568004649947874797n, 10553178144107943212n, 3674159897003727796n, 13191472680134929015n, 4592699871254659745n, 16489340850168661269n, 1129188820640936778n, 10305838031355413293n, 3011586022114279438n, 12882297539194266616n, 8376168546070237202n, 16102871923992833270n, 10470210682587796502n, 10064294952495520794n, 1932195658189984910n, 12580368690619400992n, 11638616609592256945n, 15725460863274251240n, 14548270761990321182n, 9828413039546407025n, 9092669226243950738n, 12285516299433008781n, 15977522551232326327n, 15356895374291260977n, 6136845133758244197n, 9598059608932038110n, 15364743254667372383n, 11997574511165047638n, 9982557031479439671n, 14996968138956309548n, 3254824252494523781n, 9373105086847693467n, 11257637194663853171n, 11716381358559616834n, 9460360474902428559n, 14645476698199521043n, 2602078556773259891n, 18306845872749401303n, 17087656251248738576n, 11441778670468375814n, 17597314184671543466n, 14302223338085469768n, 12773270693984653525n, 17877779172606837210n, 15966588367480816906n, 11173611982879273256n, 14590803748102898470n, 13967014978599091570n, 18238504685128623088n, 17458768723248864463n, 13574758819556003052n, 10911730452030540289n, 15401753289863583763n, 13639663065038175362n, 5417133557047315992n, 17049578831297719202n, 15994788983163920798n, 10655986769561074501n, 14608429132904838403n, 13319983461951343127n, 4425478360848884291n, 16649979327439178909n, 920161932633717460n, 10406237079649486818n, 2880944217109767365n, 13007796349561858522n, 12824552308241985014n, 16259745436952323153n, 6807318348447705459n, 10162340898095201970n, 15783789013848285672n, 12702926122619002463n, 10506364230455581282n, 15878657653273753079n, 8521269269642088699n, 9924161033296095674n, 12243322321167387293n, 12405201291620119593n, 6080780864604458308n, 15506501614525149491n, 12212662099182960789n, 9691563509078218432n, 5327070802775656541n, 12114454386347773040n, 6658838503469570676n, 15143067982934716300n, 8323548129336963345n, 9464417489334197687n, 14425589617690377899n, 11830521861667747109n, 13420301003685584469n, 14788152327084683887n, 2940318199324816875n, 9242595204427927429n, 8755227902219092403n, 11553244005534909286n, 15555720896201253407n, 14441555006918636608n, 10221279083396790951n, 18051943758648295760n, 12776598854245988689n, 11282464849155184850n, 7985374283903742931n, 14103081061443981063n, 758345818024902856n, 17628851326804976328n, 14782990327813292282n, 11018032079253110205n, 9239368954883307676n, 13772540099066387756n, 16160897212031522499n, 17215675123832984696n, 1754377441329851508n, 10759796952395615435n, 1096485900831157192n, 13449746190494519293n, 15205665431321110202n, 16812182738118149117n, 5172023733869224041n, 10507614211323843198n, 5538357842881958977n, 13134517764154803997n, 16146319340457224530n, 16418147205193504997n, 6347841120289366950n, 10261342003245940623n, 6273243709394548296n, 12826677504057425779n, 3229868618315797466n, 16033346880071782223n, 17872393828176910545n, 10020841800044863889n, 18087775170251650946n, 12526052250056079862n, 8774660907532399971n, 15657565312570099828n, 1744954097560724156n, 9785978320356312392n, 10313968347830228405n, 12232472900445390490n, 12892460434787785506n, 15290591125556738113n, 6892203506629956075n, 9556619453472961320n, 15836842237712192307n, 11945774316841201651n, 1349308723430688768n, 14932217896051502063n, 15521693959570524672n, 9332636185032188789n, 16618587752372659776n, 11665795231290235987n, 6938176635183661008n, 14582244039112794984n, 4061034775552188356n, 18227805048890993730n, 5076293469440235445n, 11392378155556871081n, 7784369436827535057n, 14240472694446088851n, 14342147814461806725n, 17800590868057611064n, 13315998749649870503n, 11125369292536006915n, 8322499218531169064n, 13906711615670008644n, 5791438004736573426n, 17383389519587510805n, 7239297505920716783n, 10864618449742194253n, 6830403950414141941n, 13580773062177742816n, 13149690956445065330n, 16975966327722178520n, 16437113695556331663n, 10609978954826361575n, 10273196059722707289n, 13262473693532951969n, 8229809056225996208n, 16578092116916189961n, 14898947338709883164n, 10361307573072618726n, 2394313059052595121n, 12951634466340773407n, 12216263360670519709n, 16189543082925966759n, 10658643182410761733n, 10118464426828729224n, 13579181016647807939n, 12648080533535911530n, 16973976270809759924n, 15810100666919889413n, 11994098301657424097n, 9881312916824930883n, 9802154447749584012n, 12351641146031163604n, 7641007041259592112n, 15439551432538954505n, 9551258801574490140n, 9649719645336846565n, 17498751797052526097n, 12062149556671058207n, 8038381691033493909n, 15077686945838822759n, 5436291095364479483n];
var _M0FPC28internal7strconv12double__info = new _M0TPC28internal7strconv9FloatInfo(52, 11, -1023);
var _M0FPC28internal7strconv25min__exponent__fast__path = 18446744073709551594n;
var _M0FPC28internal7strconv25max__exponent__fast__path = 22n;
var _M0FPC28internal7strconv36max__exponent__disguised__fast__path = 37n;
var _M0FPC28internal7strconv25max__mantissa__fast__path = 9007199254740992n;
var _M0FPC28internal7strconv6powtab = [1, 3, 6, 9, 13, 16, 19, 23, 26, 29, 33, 36, 39, 43, 46, 49, 53, 56, 59];
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1337 = { _0: 0, _1: "" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1338 = { _0: 1, _1: "5" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1339 = { _0: 1, _1: "25" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1340 = { _0: 1, _1: "125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1341 = { _0: 2, _1: "625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1342 = { _0: 2, _1: "3125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1343 = { _0: 2, _1: "15625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1344 = { _0: 3, _1: "78125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1345 = { _0: 3, _1: "390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1346 = { _0: 3, _1: "1953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1347 = { _0: 4, _1: "9765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1348 = { _0: 4, _1: "48828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1349 = { _0: 4, _1: "244140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1350 = { _0: 4, _1: "1220703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1351 = { _0: 5, _1: "6103515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1352 = { _0: 5, _1: "30517578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1353 = { _0: 5, _1: "152587890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1354 = { _0: 6, _1: "762939453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1355 = { _0: 6, _1: "3814697265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1356 = { _0: 6, _1: "19073486328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1357 = { _0: 7, _1: "95367431640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1358 = { _0: 7, _1: "476837158203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1359 = { _0: 7, _1: "2384185791015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1360 = { _0: 7, _1: "11920928955078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1361 = { _0: 8, _1: "59604644775390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1362 = { _0: 8, _1: "298023223876953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1363 = { _0: 8, _1: "1490116119384765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1364 = { _0: 9, _1: "7450580596923828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1365 = { _0: 9, _1: "37252902984619140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1366 = { _0: 9, _1: "186264514923095703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1367 = { _0: 10, _1: "931322574615478515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1368 = { _0: 10, _1: "4656612873077392578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1369 = { _0: 10, _1: "23283064365386962890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1370 = { _0: 10, _1: "116415321826934814453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1371 = { _0: 11, _1: "582076609134674072265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1372 = { _0: 11, _1: "2910383045673370361328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1373 = { _0: 11, _1: "14551915228366851806640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1374 = { _0: 12, _1: "72759576141834259033203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1375 = { _0: 12, _1: "363797880709171295166015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1376 = { _0: 12, _1: "1818989403545856475830078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1377 = { _0: 13, _1: "9094947017729282379150390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1378 = { _0: 13, _1: "45474735088646411895751953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1379 = { _0: 13, _1: "227373675443232059478759765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1380 = { _0: 13, _1: "1136868377216160297393798828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1381 = { _0: 14, _1: "5684341886080801486968994140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1382 = { _0: 14, _1: "28421709430404007434844970703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1383 = { _0: 14, _1: "142108547152020037174224853515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1384 = { _0: 15, _1: "710542735760100185871124267578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1385 = { _0: 15, _1: "3552713678800500929355621337890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1386 = { _0: 15, _1: "17763568394002504646778106689453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1387 = { _0: 16, _1: "88817841970012523233890533447265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1388 = { _0: 16, _1: "444089209850062616169452667236328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1389 = { _0: 16, _1: "2220446049250313080847263336181640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1390 = { _0: 16, _1: "11102230246251565404236316680908203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1391 = { _0: 17, _1: "55511151231257827021181583404541015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1392 = { _0: 17, _1: "277555756156289135105907917022705078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1393 = { _0: 17, _1: "1387778780781445675529539585113525390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1394 = { _0: 18, _1: "6938893903907228377647697925567626953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1395 = { _0: 18, _1: "34694469519536141888238489627838134765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1396 = { _0: 18, _1: "173472347597680709441192448139190673828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1397 = { _0: 19, _1: "867361737988403547205962240695953369140625" };
var _M0FPC28internal7strconv19left__shift__cheats = [_M0FPC28internal7strconv19left__shift__cheatsN5tupleS1337, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1338, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1339, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1340, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1341, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1342, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1343, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1344, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1345, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1346, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1347, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1348, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1349, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1350, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1351, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1352, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1353, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1354, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1355, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1356, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1357, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1358, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1359, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1360, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1361, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1362, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1363, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1364, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1365, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1366, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1367, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1368, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1369, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1370, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1371, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1372, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1373, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1374, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1375, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1376, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1377, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1378, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1379, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1380, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1381, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1382, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1383, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1384, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1385, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1386, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1387, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1388, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1389, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1390, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1391, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1392, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1393, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1394, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1395, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1396, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1397];
var _M0FPC28internal7strconv10int__pow10 = [1n, 10n, 100n, 1000n, 10000n, 100000n, 1000000n, 10000000n, 100000000n, 1000000000n, 10000000000n, 100000000000n, 1000000000000n, 10000000000000n, 100000000000000n, 1000000000000000n];
var _M0FPC28internal7strconv5table = [1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000, 100000000000, 1e+12, 1e+13, 1e+14, 1e+15, 1e+16, 1e+17, 1e+18, 1e+19, 1e+20, 1e+21, 1e+22, 0, 0, 0, 0, 0, 0, 0, 0, 0];
var _M0FPC28internal7strconv12checked__mulN6constrS1563 = 0n;
var _M0FPC14json4null = _M0DTPC14json4Json4Null__;
var _M0FPC14json17int__pow10__table = [1n, 10n, 100n, 1000n, 10000n, 100000n, 1000000n, 10000000n, 100000000n, 1000000000n, 10000000000n, 100000000000n, 1000000000000n, 10000000000000n, 100000000000000n, 1000000000000000n];
var _M0FPC14json12pow10__table = [1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000, 100000000000, 1e+12, 1e+13, 1e+14, 1e+15, 1e+16, 1e+17, 1e+18, 1e+19, 1e+20, 1e+21, 1e+22, 0, 0, 0, 0, 0, 0, 0, 0, 0];
var _M0FPC14json12checked__mulN6constrS1842 = 0n;
var _M0FP39hoskinson9jenevelle3idb9sha256__k = [1116352408, 1899447441, -1245643825, -373957723, 961987163, 1508970993, -1841331548, -1424204075, -670586216, 310598401, 607225278, 1426881987, 1925078388, -2132889090, -1680079193, -1046744716, -459576895, -272742522, 264347078, 604807628, 770255983, 1249150122, 1555081692, 1996064986, -1740746414, -1473132947, -1341970488, -1084653625, -958395405, -710438585, 113926993, 338241895, 666307205, 773529912, 1294757372, 1396182291, 1695183700, 1986661051, -2117940946, -1838011259, -1564481375, -1474664885, -1035236496, -949202525, -778901479, -694614492, -200395387, 275423344, 430227734, 506948616, 659060556, 883997877, 958139571, 1322822218, 1537002063, 1747873779, 1955562222, 2024104815, -2067236844, -1933114872, -1866530822, -1538233109, -1090935817, -965641998];
var _M0FP39hoskinson9jenevelle3idb19sha256__hex__digits = new _M0TPB5ArrayGsE(["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f"], 16);
var _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS2338 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS2339 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2355 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2356 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2357 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle12v5__lighting10vec3__zeroN6recordS2591 = new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(0, 0, 0);
var _M0MP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile16webgpu__portableN6recordS2592 = new _M0TP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile("webgpu_portable_depth32float", 0, 0, 64, 65536, 24, 2048, 402653184, 419430400, 65536, "direct_punctual_and_hemisphere_unshadowed");
var _M0MP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile16webgl2__portableN6recordS2593 = new _M0TP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile("webgl2_portable_depth_component24", 1, 1, 64, 16384, 16, 1024, 67108864, 83886080, 65536, "direct_punctual_and_hemisphere_unshadowed");
var _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2702 = new _M0TP39hoskinson9jenevelle11v5__lookdev14RationalSample(0n, 24n);
var _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2703 = new _M0TP39hoskinson9jenevelle11v5__lookdev14RationalSample(6n, 24n);
var _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2704 = new _M0TP39hoskinson9jenevelle11v5__lookdev14RationalSample(12n, 24n);
var _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2705 = new _M0TP39hoskinson9jenevelle11v5__lookdev14RationalSample(18n, 24n);
var _M0MP39hoskinson9jenevelle12v5__material17SamplerDescriptor13default__gltfN6recordS2760 = new _M0TP39hoskinson9jenevelle12v5__material17SamplerDescriptor(2, 2, 1, 5);
var _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags4noneN6recordS2761 = new _M0TP39hoskinson9jenevelle12v5__material14ExtensionFlags(0);
var _M0MP39hoskinson9jenevelle12v5__material14SlotIndexTable11all__absentN6recordS2774 = new _M0TP39hoskinson9jenevelle12v5__material14SlotIndexTable(-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 0, 0);
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2848 = 1;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2849 = 2;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2850 = 4;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2851 = 8;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2852 = 16;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2853 = 32;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2854 = 64;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2855 = 128;
var _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2856 = 256;
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2870 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2871 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(5, 5, "extensions.KHR_materials_clearcoat.clearcoatTexture", 0, 0, 0, 4, 164, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2870);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2872 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2873 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(6, 6, "extensions.KHR_materials_clearcoat.clearcoatRoughnessTexture", 0, 0, 1, 8, 168, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2872);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2874 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2875 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(7, 7, "extensions.KHR_materials_clearcoat.clearcoatNormalTexture", 0, 0, 5, 2, 172, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2874);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2876 = "KHR_materials_transmission";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2877 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(8, 8, "extensions.KHR_materials_transmission.transmissionTexture", 0, 0, 0, 4, 176, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2876);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2878 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2879 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(9, 9, "extensions.KHR_materials_volume.thicknessTexture", 0, 0, 1, 8, 180, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2878);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2880 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2881 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(10, 10, "extensions.KHR_materials_specular.specularTexture", 0, 0, 3, 32, 184, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2880);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2882 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2883 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(11, 11, "extensions.KHR_materials_specular.specularColorTexture", 1, 0, 5, 1, 188, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2882);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2884 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2885 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(12, 12, "extensions.KHR_materials_sheen.sheenColorTexture", 1, 0, 5, 1, 192, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2884);
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2886 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2887 = new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(13, 13, "extensions.KHR_materials_sheen.sheenRoughnessTexture", 0, 0, 3, 32, 196, _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6constrS2886);
var _M0MP39hoskinson9jenevelle12v5__material19MaterialPackOptions17default__unpackedN6recordS4030 = new _M0TP39hoskinson9jenevelle12v5__material19MaterialPackOptions(false, false, false, false);
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS4942 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS4943 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limitsN6constrS4944 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4945 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("null_reason must explain unavailable cross-API fields");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4946 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4945);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4947 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGPU receipt must keep gl_max_texture_image_units null");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4948 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4947);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4949 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGPU receipt requires both maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4950 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4949);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS4951 = { _0: 16, _1: 16 };
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4952 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS4951);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4953 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGL2 receipt must keep WebGPU stage limits null");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4954 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4953);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS4955 = { _0: 16, _1: 16 };
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4956 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS4955);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4957 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGL2 receipt requires MAX_TEXTURE_IMAGE_UNITS");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4958 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4957);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5054 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("base_color_factor", 0);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5055 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("emissive_rgb_strength", 16);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5056 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("pbr_params", 32);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5057 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("alpha_ior_trans_thick", 48);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5058 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("attenuation_rgb_distance", 64);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5059 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("coat_specular", 80);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5060 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("specular_color_sheen_rough", 96);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5061 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("sheen_color_reserved", 112);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5062 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("flags_and_uv_base", 128);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5063 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("slots_0", 144);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5064 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("slots_1", 160);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5065 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("slots_2", 176);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5066 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("slots_3", 192);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5067 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("reserved_0", 208);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5068 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("reserved_1", 224);
var _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5069 = new _M0TP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffset("reserved_2", 240);
var _M0MP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence4noneN6recordS5101 = new _M0TP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence(false, 0, 0, false, false, false);
var _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5221 = 0;
var _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5222 = 1;
var _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5223 = 2;
var _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5224 = 3;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5227 = 0;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5228 = 1;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5229 = 2;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5230 = 3;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5231 = 4;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5232 = 5;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5233 = 6;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5234 = 7;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5235 = 8;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5236 = 9;
var _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5298 = 0;
var _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5299 = 1;
var _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5300 = 2;
var _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5377 = new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(1, 0.98, 0.95);
var _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5378 = new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(-0.5, -0.8, -0.3);
var _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5379 = new _M0TP39hoskinson9jenevelle12v5__lighting16DirectionalLight(1, _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5377, 3, _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5378, true, true);
var _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6constrS5380 = new _M0DTP39hoskinson9jenevelle12v5__lighting5Light11Directional(_M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5379);
var _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5381 = new _M0TP39hoskinson9jenevelle12v5__lighting10LightEntry(_M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6constrS5380, 1, 10, true);
var _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5382 = new _M0TP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequest(1, 0, 0.5, false, false, 2);
var _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5383 = new _M0TP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequest(2, 1, 0.5, true, false, 3);
var _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5384 = new _M0TP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequest(3, 2, 0.5, false, false, 5);
(() => {
  _M0FP39hoskinson9jenevelle3src12js__rt__boot();
})();
(() => {
  _M0FP39hoskinson9jenevelle3idb13js__idb__boot();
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
var _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__iorN6constrS2838 = "KHR_materials_ior";
var _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__iorN6constrS2839 = "KHR_materials_ior";
var _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895 = "KHR_texture_transform";
var _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__bindingN6constrS2921 = "KHR_texture_transform";
var _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__bindingN6constrS2922 = "KHR_texture_transform";
var _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2735 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(0);
var _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2736 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(1);
var _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2737 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(2);
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2953 = "KHR_materials_emissive_strength";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2954 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2955 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2956 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2957 = "KHR_materials_transmission";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2958 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2959 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2960 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2961 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2962 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2963 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2964 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2965 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2966 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2967 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2968 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2969 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2970 = "KHR_materials_sheen";
var _M0FPB4seed = _M0FPB12random__seed();
var _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406 = "KHR_texture_transform";
var _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN5tupleS3407 = { _0: 0, _1: 0 };
var _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN5tupleS3408 = { _0: 1, _1: 1 };
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__codeN6constrS2748 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(0);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__codeN6constrS2749 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(1);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2752 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(0);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2753 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(1);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2754 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(2);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2755 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(3);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2756 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(4);
var _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2757 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(5);
var _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2743 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(0);
var _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2744 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(1);
var _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2745 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(2);
var _M0FP39hoskinson9jenevelle12v5__material18json__expect__boolN6constrS3211 = new _M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(true);
var _M0FP39hoskinson9jenevelle12v5__material18json__expect__boolN6constrS3212 = new _M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(false);
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502 = "KHR_materials_clearcoat";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3503 = "KHR_materials_transmission";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504 = "KHR_materials_volume";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3505 = "KHR_materials_ior";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506 = "KHR_materials_specular";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507 = "KHR_materials_sheen";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3508 = "KHR_materials_emissive_strength";
var _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3509 = "KHR_materials_unlit";
var _M0FPC28internal7strconv17parse__scientificN8exp__numS1435 = 0n;
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4795 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("target_selector", "requested_sample_count must be >= 1");
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4796 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4795);
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4797 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("target_selector", "presentation format incompatible with backend");
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4798 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4797);
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4799 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25NoAdmissibleTargetProfile("no admissible HDR, LDR, or visible static checkpoint path; blank frame refused");
var _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4800 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4799);
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4253 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20InvalidToneMapConfig("exposure must be finite and strictly positive");
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4254 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4253);
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4255 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20InvalidToneMapConfig("working_space must equal pinned linear-srgb-rec709");
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4256 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4255);
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4257 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20InvalidToneMapConfig("threejs_ref_commit must match pinned reference commit");
var _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4258 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4257);
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4260 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard("bloom_config", "bloom threshold must be evaluated in scene-linear HDR before tone mapping");
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4261 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4260);
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4262 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_config", "bloom threshold_linear must be finite and >= 0");
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4263 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4262);
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4264 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_config", "bloom intensity must be finite and >= 0");
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4265 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4264);
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4266 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_config", "bloom mip_levels must be in 1..<=8");
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4267 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4266);
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4268 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_config", "bloom separable_axis_order must match pinned horizontal_then_vertical");
var _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4269 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4268);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4384 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("plan_header", "plan backend disagrees with capability probe backend");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4385 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4384);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4386 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25NoAdmissibleTargetProfile("static checkpoint profile must preserve visible checkpoint");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4387 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4386);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4388 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("static_checkpoint", "static checkpoint fallback must not execute blank render passes");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4389 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4388);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4390 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("ldr_profile", "ldr_color_attachment_or_blending_unsupported");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4391 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation("post_graph", "core_pipeline", "graph missing one or more required core stages (opaque, snapshot resolve, foreground, final resolve, tone mapping, srgb presentation)");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4392 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource("ssao", -1, "SSAO requires SsaoInputReplay strictly before SsaoOcclusion");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4393 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation("v5_proofs::graph_admissible", "kernel_admission_gate", "v5_proofs::graph_admissible rejected post graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4394 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4393);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4395 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(2, "bloom passes present while bloom_profile.enabled is false");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4396 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4395);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4397 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("bloom", "linear HDR bloom cannot run on non-HDR degraded target profile");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4398 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4397);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4399 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_pyramid", "bloom downsample levels must complete before upsample levels");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4400 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4399);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4401 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18BloomPyramidHazard("bloom_composite", "bloom composite must follow upsample pyramid");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4402 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4401);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4403 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard("bloom_config", "bloom threshold configured after tone mapping");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4404 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4403);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4405 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(0, "missing explicit OptionalPassDecision for SSAO");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4406 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4405);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4407 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(0, "SSAO decision requires a non-empty reason_code");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4408 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4407);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4409 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError27DisabledOptionalPassSampled("ssao_occlusion", 0, -1);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4410 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4409);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4411 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(0, "SSAO marked Enabled but replay/occlusion passes absent from graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4412 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4411);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4413 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(0, "SSAO marked inactive but SSAO passes present in graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4414 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4413);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4415 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(1, "missing explicit OptionalPassDecision for SDR anti-aliasing");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4416 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4415);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4417 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(1, "SDR AA decision requires a non-empty reason_code");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4418 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4417);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4419 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(1, "disabled SDR AA presented as Enabled while absent from graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4420 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4419);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4421 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(1, "SDR AA marked inactive while pass present in graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4422 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4421);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4423 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(2, "missing explicit OptionalPassDecision for linear HDR bloom");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4424 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4423);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4425 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(2, "bloom decision requires a non-empty reason_code");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4426 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4425);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4427 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(2, "bloom marked Enabled while bloom passes absent from graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4428 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4427);
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4429 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28OptionalPassDecisionMismatch(2, "bloom marked inactive while bloom passes present in graph");
var _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4430 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4429);
var _M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abiN6constrS5072 = new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError17OffsetOutOfBounds("reflected UV table exceeds 672 B bound");
var _M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abiN6constrS5073 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abiN6constrS5072);
var _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hexN3hexS4043 = "0123456789abcdef";
var _M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16N6digitsS2430 = "0123456789abcdef";
var _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN3skyS2452 = { _0: 0.62, _1: 0.72, _2: 0.88 };
var _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN6groundS2453 = { _0: 0.18, _1: 0.16, _2: 0.14 };
var _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN2upS2454 = { _0: 0, _1: 1, _2: 0 };
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5012 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21Unit15PolicyViolation("SPEC-R2-L01: SSAO unit 15 is allowed only in opaque/masked variants");
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5013 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5012);
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5014 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21Unit15PolicyViolation("SPEC-R2-L01: opaque snapshot unit 15 is allowed only in foreground transmissive/blended passes");
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5015 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5014);
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5016 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21Unit15PolicyViolation("SPEC-R2-L01: SSAO result and opaque snapshot are mutually exclusive on unit 15");
var _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5017 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5016);
var _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2594 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("importance_score must be finite and >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2595 = new _M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2594);
var _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2596 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError20InvalidBudgetProfile("importance_quant_scale must be > 0");
var _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2597 = new _M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2596);
var _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2495 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("vec3");
var _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2496 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2495);
var _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2497 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError16ZeroLengthVector("vec3");
var _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2498 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2497);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2502 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("DirectionalLight");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2503 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2502);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2504 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("DirectionalLight color and intensity must be >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2505 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2504);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2506 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("PointLight");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2507 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2506);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2508 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("PointLight color, intensity, range must be >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2509 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2508);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2510 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("PointLight shadow_near must be in (0, range)");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2511 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2510);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2512 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("SpotLight");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2513 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2512);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2514 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("SpotLight color, intensity, range must be >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2515 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2514);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2516 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17InvalidConeAngles("SpotLight requires 0 <= inner < outer <= PI/2");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2517 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2516);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2518 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("SpotLight shadow_near must be in (0, range)");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2519 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2518);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2520 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("AmbientLight");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2521 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2520);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2522 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("AmbientLight color and intensity must be >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2523 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2522);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2524 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError14NonFiniteInput("HemisphereLight");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2525 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2524);
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2526 = new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError12InvalidRange("HemisphereLight colors and intensity must be >= 0");
var _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2527 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2526);
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4989 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4990 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4991 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4992 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4993 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4994 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4995 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4996 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4997 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4998 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4999 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5000 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5001 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5002 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5003 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5004 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5005 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5006 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5007 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5008 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5009 = true;
var _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5010 = true;
var _M0FP39hoskinson9jenevelle14v5__webgpu__hw33detect__software__renderer__tokenN6constrS5156 = "warp";
var _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5185 = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28IncompleteHostGraphicsRecord("gpu_model");
var _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5186 = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28IncompleteHostGraphicsRecord("driver");
var _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5187 = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28IncompleteHostGraphicsRecord("graphics_backend");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5393 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("frame_input_invalid");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5394 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("renderer_generation_must_be_positive");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5395 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_material_decode_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5396 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_material_compile_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5397 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_shader_reflected_abi_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5398 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_shader_unit_budget_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5399 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_lighting_selection_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5400 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_render_upload_orchestration_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5401 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_ibl_blank_environment_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5402 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_postfx_compile_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5403 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_webgpu_hw_generation_refused");
var _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5404 = new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE3Err("v5_render_coverage_plan_refused");
var _M0FP49hoskinson9jenevelle11v5__browser6bridge29v5__assemble__candidate__jsonN6recordS5467 = new _M0TP39hoskinson9jenevelle10v5__render14RationalSample(0, 24);
var _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6recordS5476 = new _M0TP39hoskinson9jenevelle10v5__render14RationalSample(0, 24);
var _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6constrS5477 = false;
var _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6constrS5478 = true;
var _M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidenceN6constrS5312 = new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError24MissingLedgerRequirement("admitted_count_mismatch");
var _M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidenceN6constrS5313 = new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidenceN6constrS5312);
function _M0MPC16string10StringView12unsafe__view(self, start, end) {
  return new _M0TPC16string10StringView(self.str, self.start + start | 0, self.start + end | 0);
}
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
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRPB5ArrayGiEEE(dst, dst_offset, src, src_offset, len) {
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
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGjEE(dst, dst_offset, src, src_offset, len) {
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
function _M0MPB18UninitializedArray12unsafe__blitGRP39hoskinson9jenevelle12v5__material9UvBindingE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRPB5ArrayGiEEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGyE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGyEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGcE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGcEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGjE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGjEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGRP39hoskinson9jenevelle12v5__material9UvBindingE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGRP39hoskinson9jenevelle12v5__material9UvBindingE(dst, dst_offset, src, src_offset, blit_len);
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
function _M0MPB18UninitializedArray23unsafe__make__and__blitGjE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGjE(dst, dst_offset, src, src_offset, blit_len);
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
function _M0MPB13StringBuilder13write__objectGsE(self, obj) {
  _M0IP016_24default__implPB4Show6outputGsE(obj, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(src, allocate_len, len, src_offset, dst_offset) {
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
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGRP39hoskinson9jenevelle12v5__material9UvBindingE(src, allocate_len, src_offset, dst_offset, len);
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
function _M0MPB18UninitializedArray23make__and__blit_2einnerGjE(src, allocate_len, len, src_offset, dst_offset) {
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
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGjE(src, allocate_len, src_offset, dst_offset, len);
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
function _M0FPB32code__point__of__surrogate__pair(leading, trailing) {
  return (((Math.imul(leading - 55296 | 0, 1024) | 0) + trailing | 0) - 56320 | 0) + 65536 | 0;
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render15EvidenceVerdictE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render13EvidenceScopeE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__render13EvidenceScopePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx13RenderBackendE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx13RenderBackendPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx15HandleLifecycleE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx15HandleLifecyclePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx11SdrAaMethodE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx11SdrAaMethodPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx17OptionalPassStateE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx16AttachmentFormatE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx11ColorDomainE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__postfx11ColorDomainPB2Eq5equal(x, y);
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
function _M0IP016_24default__implPB4Show6outputGsE(self, logger) {
  logger.method_table.method_0(logger.self, self);
}
function _M0MPB4Iter4nextGUsRPC14json4JsonEE(self) {
  const _func = self.f;
  const result = _func();
  const _bind = self.size_hint;
  if (result === undefined) {
    self.size_hint = _M0MPB4Iter4nextN6constrS676GUsRPC14json4JsonEE;
  } else {
    if (_bind === undefined) {
    } else {
      const _Some = _bind;
      const _n = _Some;
      self.size_hint = _n > 0 ? _n - 1 | 0 : _M0MPB4Iter4nextN6constrS675GUsRPC14json4JsonEE;
    }
  }
  return result;
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC14uint4UInt18to__string_2einner(self, radix) {
  return _M0FPB20uint__to__string__js(self, radix);
}
function _M0MPB4Iter4IterGUsRPC14json4JsonEE(f, size_hint) {
  let size_hint$2;
  if (size_hint === undefined) {
    size_hint$2 = undefined;
  } else {
    const _Some = size_hint;
    const _n = _Some;
    size_hint$2 = _n > 0 ? _n : _M0MPB4Iter4IterN6constrS687GUsRPC14json4JsonEE;
  }
  return new _M0TPB4IterGUsRPC14json4JsonEE(f, size_hint$2);
}
function _M0MPC16string10StringView11code__units(self) {
  const _p = self.str.length;
  let _bind;
  if (_p <= 0) {
    _bind = [];
  } else {
    const _p$2 = $make_array_len_and_init(_p, self.str.charCodeAt(0));
    let _tmp = 1;
    while (true) {
      const _p$3 = _tmp;
      if (_p$3 < _p) {
        if (_p$3 >>> 0 < _p$2.length) {
          _p$2[_p$3] = self.str.charCodeAt(_p$3);
        } else {
          $oob();
        }
        _tmp = _p$3 + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    _bind = _p$2;
  }
  const _bind$2 = self.start;
  const _bind$3 = self.end;
  const _bind$4 = _bind.length;
  const _bind$5 = _bind$2 < 0 ? 0 : _bind$2 > _bind$4 ? _bind$4 : _bind$2;
  const _bind$6 = _bind$3 < 0 ? 0 : _bind$3 > _bind$4 ? _bind$4 : _bind$3;
  return new _M0TPB9ArrayViewGkE(_bind, _bind$5, _bind$6 > _bind$5 ? _bind$6 : _bind$5);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0MPC16string6String24char__length__ge_2einner(self, len, start, end) {
  let end$2;
  if (end === undefined) {
    end$2 = self.length;
  } else {
    const _Some = end;
    end$2 = _Some;
  }
  let _tmp = start;
  let _tmp$2 = 0;
  while (true) {
    const index = _tmp;
    const count = _tmp$2;
    if (index < end$2 && count < len) {
      const c1 = self.charCodeAt(index);
      if (c1 >= 55296 && c1 <= 56319 && (index + 1 | 0) < end$2) {
        const c2 = self.charCodeAt(index + 1 | 0);
        if (c2 >= 56320 && c2 <= 57343) {
          _tmp = index + 2 | 0;
          _tmp$2 = count + 1 | 0;
          continue;
        } else {
          $panic("invalid surrogate pair");
        }
      }
      _tmp = index + 1 | 0;
      _tmp$2 = count + 1 | 0;
      continue;
    } else {
      return count >= len;
    }
  }
}
function _M0MPC16string6String31offset__of__nth__char__backward(self, n, start_offset, end_offset) {
  let _tmp = end_offset;
  let _tmp$2 = 0;
  while (true) {
    const utf16_offset = _tmp;
    const char_count = _tmp$2;
    if ((utf16_offset - 1 | 0) >= start_offset && char_count < n) {
      const c = self.charCodeAt(utf16_offset - 1 | 0);
      if (c >= 56320 && c <= 57343) {
        _tmp = utf16_offset - 2 | 0;
        _tmp$2 = char_count + 1 | 0;
        continue;
      } else {
        _tmp = utf16_offset - 1 | 0;
        _tmp$2 = char_count + 1 | 0;
        continue;
      }
    } else {
      return char_count < n || utf16_offset < start_offset ? undefined : utf16_offset;
    }
  }
}
function _M0MPC16string6String30offset__of__nth__char__forward(self, n, start_offset, end_offset) {
  if (start_offset >= 0 && start_offset <= end_offset) {
    let _tmp = start_offset;
    let _tmp$2 = 0;
    while (true) {
      const utf16_offset = _tmp;
      const char_count = _tmp$2;
      if (utf16_offset < end_offset && char_count < n) {
        const c = self.charCodeAt(utf16_offset);
        if (c >= 55296 && c <= 56319) {
          _tmp = utf16_offset + 2 | 0;
          _tmp$2 = char_count + 1 | 0;
          continue;
        } else {
          _tmp = utf16_offset + 1 | 0;
          _tmp$2 = char_count + 1 | 0;
          continue;
        }
      } else {
        return char_count < n || utf16_offset >= end_offset ? undefined : utf16_offset;
      }
    }
  } else {
    return $panic("Invalid start index");
  }
}
function _M0MPC16string6String29offset__of__nth__char_2einner(self, i, start, end) {
  let end$2;
  if (end === undefined) {
    end$2 = self.length;
  } else {
    const _Some = end;
    end$2 = _Some;
  }
  return i >= 0 ? _M0MPC16string6String30offset__of__nth__char__forward(self, i, start, end$2) : _M0MPC16string6String31offset__of__nth__char__backward(self, -i | 0, start, end$2);
}
function _M0IPB13StringBuilderPB6Logger11write__view(self, str) {
  self.val = `${self.val}${_M0MPC16string10StringView9to__owned(str)}`;
}
function _M0MPC15array5Array13Array_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(capacity) {
  return capacity >= 0 ? (capacity === 0 ? new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material9UvBindingE([], 0) : new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material9UvBindingE(new Array(capacity), 0)) : $panic("capacity must be non-negative");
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
function _M0MPC15array5Array8capacityGRP39hoskinson9jenevelle12v5__material9UvBindingE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGcE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGjE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGiE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array14resize__bufferGRP39hoskinson9jenevelle12v5__material9UvBindingE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(old_buf, new_capacity, copy_len, 0, 0);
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
function _M0MPC15array5Array14resize__bufferGjE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGjE(old_buf, new_capacity, copy_len, 0, 0);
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
function _M0MPC15array5Array7reallocGRP39hoskinson9jenevelle12v5__material9UvBindingE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGRP39hoskinson9jenevelle12v5__material9UvBindingE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGRP39hoskinson9jenevelle12v5__material9UvBindingE(self, new_cap);
}
function _M0MPC15array5Array7reallocGcE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGcE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGcE(self, new_cap);
}
function _M0MPC15array5Array7reallocGjE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGjE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGjE(self, new_cap);
}
function _M0MPC15array5Array7reallocGiE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGiE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGiE(self, new_cap);
}
function _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGRP39hoskinson9jenevelle12v5__material9UvBindingE(self, self.len + 1 | 0);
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
function _M0MPC15array5Array4pushGjE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGjE(self, self.len + 1 | 0);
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
function _M0MPC16string10StringView3get(self, idx) {
  return idx >= 0 && idx < (self.end - self.start | 0) ? self.str.charCodeAt(self.start + idx | 0) : -1;
}
function _M0MPC16string10StringView9get__char(self, idx) {
  if (idx >= 0 && idx < (self.end - self.start | 0)) {
    const c = self.str.charCodeAt(self.start + idx | 0);
    if (c >= 55296 && c <= 56319) {
      if ((idx + 1 | 0) < (self.end - self.start | 0)) {
        const next = self.str.charCodeAt(self.start + (idx + 1 | 0) | 0);
        return next >= 56320 && next <= 57343 ? _M0FPB32code__point__of__surrogate__pair(c, next) : -1;
      } else {
        return -1;
      }
    } else {
      return c >= 56320 && c <= 57343 ? -1 : c;
    }
  } else {
    return -1;
  }
}
function _M0IPC13int3IntPB4Show10to__string(self) {
  return _M0MPC13int3Int18to__string_2einner(self, 10);
}
function _M0MPC15array5Array20unsafe__make__uninitGyE(len) {
  return new _M0TPB5ArrayGyE(new Uint8Array(len), len);
}
function _M0MPC15array5Array20unsafe__make__uninitGjE(len) {
  return new _M0TPB5ArrayGjE(new Array(len), len);
}
function _M0MPC15array5Array20unsafe__make__uninitGsE(len) {
  return new _M0TPB5ArrayGsE(new Array(len), len);
}
function _M0MPC15array5Array20unsafe__make__uninitGORP39hoskinson9jenevelle12v5__material9UvBindingE(len) {
  return new _M0TPB5ArrayGORP39hoskinson9jenevelle12v5__material9UvBindingE(new Array(len), len);
}
function _M0MPC16option6Option10unwrap__orGcE(self, default$$) {
  if (self === -1) {
    return default$$;
  } else {
    const _Some = self;
    const _t = _Some;
    return _t;
  }
}
function _M0MPC16option6Option3mapGRPC16string10StringViewsE(self, f) {
  if (self === undefined) {
    return undefined;
  } else {
    const _Some = self;
    const _t = _Some;
    return f(_t);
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
function _M0FPB8new__mapGsRPC14json4JsonE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind = capacity$2 - 1 | 0;
  const _bind$2 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$3 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$4 = undefined;
  return new _M0TPB3MapGsRPC14json4JsonE(_bind$3, 0, capacity$2, _bind, _bind$2, _bind$4, -1);
}
function _M0FPB8new__mapGsbE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind = capacity$2 - 1 | 0;
  const _bind$2 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$3 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$4 = undefined;
  return new _M0TPB3MapGsbE(_bind$3, 0, capacity$2, _bind, _bind$2, _bind$4, -1);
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
function _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry) {
  const _bind = self.tail;
  if (_bind === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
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
  const _bind = self.tail;
  if (_bind === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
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
function _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry, new_idx) {
  const _bind = entry.next;
  if (_bind === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGsbE(self, entry, new_idx) {
  const _bind = entry.next;
  if (_bind === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind = self.entries[idx$2];
    if (_bind === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry$2, idx$2);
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
    const _bind = self.entries[idx$2];
    if (_bind === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGsbE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind;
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
function _M0MPB3Map20rehash__place__entryGsRPC14json4JsonE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, outer);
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
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGsbE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind;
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
function _M0MPB3Map4growGsRPC14json4JsonE(self) {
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
      _M0MPB3Map20rehash__place__entryGsRPC14json4JsonE(self, _e);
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
function _M0MPB3Map15set__with__hashGsRPC14json4JsonE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsRPC14json4JsonE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGsRPC14json4JsonE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsRPC14json4JsonE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGsRPC14json4JsonE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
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
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsbE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGsbE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsbE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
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
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGsbE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsbE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3setGsRPC14json4JsonE(self, key, value) {
  _M0MPB3Map15set__with__hashGsRPC14json4JsonE(self, key, value, _M0IPC16string6StringPB4Hash4hash(key));
}
function _M0MPB3Map3setGsbE(self, key, value) {
  _M0MPB3Map15set__with__hashGsbE(self, key, value, _M0IPC16string6StringPB4Hash4hash(key));
}
function _M0MPB3Map3MapGsRPC14json4JsonE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsRPC14json4JsonE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGsRPC14json4JsonE(m, e._0, e._1);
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
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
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
function _M0MPB3Map3getGsRPC14json4JsonE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return undefined;
    } else {
      const _Some = _bind;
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
function _M0MPB3Map8containsGsRPC14json4JsonE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return false;
    } else {
      const _Some = _bind;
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
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return false;
    } else {
      const _Some = _bind;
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
function _M0MPB3Map4iterGsRPC14json4JsonE(self) {
  const curr_entry = new _M0TPB8MutLocalGORPB5EntryGsRPC14json4JsonEE(self.head);
  const len = self.size;
  const remaining = new _M0TPB8MutLocalGiE(len);
  return _M0MPB4Iter4IterGUsRPC14json4JsonEE(() => {
    _L: {
      if (remaining.val > 0) {
        const _bind = curr_entry.val;
        if (_bind === undefined) {
          break _L;
        } else {
          const _Some = _bind;
          const _x = _Some;
          const _key = _x.key;
          const _value = _x.value;
          const _next = _x.next;
          curr_entry.val = _next;
          remaining.val = remaining.val - 1 | 0;
          return { _0: _key, _1: _value };
        }
      } else {
        break _L;
      }
    }
    return undefined;
  }, len);
}
function _M0MPB3Map5iter2GsRPC14json4JsonE(self) {
  return _M0MPB3Map4iterGsRPC14json4JsonE(self);
}
function _M0MPB5Iter24nextGsRPC14json4JsonE(self) {
  return _M0MPB4Iter4nextGUsRPC14json4JsonEE(self);
}
function _M0IPC16string6StringPB4Hash4hash(self) {
  let acc = (_M0FPB4seed >>> 0) + (374761393 >>> 0) | 0;
  const _bind = self.length;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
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
function _M0MPC16double6Double8to__uint(self) {
  return self !== self ? 0 : self >= 4294967295 ? -1 : self <= 0 ? 0 : self | 0;
}
function _M0MPC16double6Double7to__int(self) {
  return self !== self ? 0 : self >= 2147483647 ? 2147483647 : self <= -2147483648 ? -2147483648 : self | 0;
}
function _M0MPC16double6Double5trunc(_tmp) {
  return Math.trunc(_tmp);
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
function _M0MPC15array5Array12unsafe__blitGsE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRPB5ArrayGiEEE(dst.buf, dst_offset, src.buf, src_offset, len);
}
function _M0MPC15array5Array4makeGyE(len, elem) {
  const arr = _M0MPC15array5Array20unsafe__make__uninitGyE(len);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < len) {
      arr.buf[i] = elem;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return arr;
}
function _M0MPC15array5Array4makeGjE(len, elem) {
  const arr = _M0MPC15array5Array20unsafe__make__uninitGjE(len);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < len) {
      arr.buf[i] = elem;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return arr;
}
function _M0MPC15array5Array4makeGORP39hoskinson9jenevelle12v5__material9UvBindingE(len, elem) {
  const arr = _M0MPC15array5Array20unsafe__make__uninitGORP39hoskinson9jenevelle12v5__material9UvBindingE(len);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < len) {
      arr.buf[i] = elem;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return arr;
}
function _M0MPC15array5Array4copyGsE(self) {
  const len = self.len;
  if (len === 0) {
    return new _M0TPB5ArrayGsE([], 0);
  }
  const arr = _M0MPC15array5Array20unsafe__make__uninitGsE(len);
  _M0MPC15array5Array12unsafe__blitGsE(arr, 0, self, 0, len);
  return arr;
}
function _M0FPC28internal7strconv10range__errGuE() {
  return new _M0DTPC16result6ResultGuRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv15range__err__str));
}
function _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE() {
  return new _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGORPC28internal7strconv6NumberE() {
  return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGuE() {
  return new _M0DTPC16result6ResultGuRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGdE() {
  return new _M0DTPC16result6ResultGdRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(self, init, f) {
  let _tmp = self;
  let _tmp$2 = init;
  let _tmp$3 = 0;
  while (true) {
    const str = _tmp;
    const ret = _tmp$2;
    const len = _tmp$3;
    _L: {
      if ((str.end - str.start | 0) >= 1) {
        const _x = str.str.charCodeAt(str.start);
        if (_x >= 48 && _x <= 57) {
          const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          _tmp = _x$2;
          _tmp$2 = f(_x - 48 | 0, ret);
          _tmp$3 = len + 1 | 0;
          continue;
        } else {
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            _tmp = _x$2;
            continue;
          } else {
            break _L;
          }
        }
      } else {
        break _L;
      }
    }
    return { _0: str, _1: ret, _2: len };
  }
}
function _M0FPC28internal7strconv13parse__digits(s, x) {
  return _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(s, x, (digit, acc) => BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(digit >>> 0))));
}
function _M0FPC28internal7strconv20try__parse__19digits(s, x) {
  let x$2 = x;
  let len = 0;
  let _tmp = s;
  while (true) {
    const s$2 = _tmp;
    let s$3;
    _L: {
      if ((s$2.end - s$2.start | 0) >= 1) {
        const _x = s$2.str.charCodeAt(s$2.start);
        if (_x >= 48 && _x <= 57) {
          const _x$2 = new _M0TPC16string10StringView(s$2.str, s$2.start + 1 | 0, s$2.end);
          if (BigInt.asUintN(64, x$2) < BigInt.asUintN(64, _M0FPC28internal7strconv17min__19digit__int)) {
            len = len + 1 | 0;
            x$2 = BigInt.asUintN(64, BigInt.asUintN(64, x$2 * 10n) + BigInt.asUintN(64, BigInt((_x - 48 | 0) >>> 0)));
            _tmp = _x$2;
            continue;
          } else {
            s$3 = s$2;
            break _L;
          }
        } else {
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(s$2.str, s$2.start + 1 | 0, s$2.end);
            _tmp = _x$2;
            continue;
          } else {
            s$3 = s$2;
            break _L;
          }
        }
      } else {
        s$3 = s$2;
        break _L;
      }
    }
    return { _0: s$3, _1: x$2, _2: len };
  }
}
function _M0FPC28internal7strconv17parse__scientific(s) {
  let s$2 = s;
  let neg_exp = false;
  let rest;
  let ch;
  _L: {
    _L$2: {
      const _bind = s$2;
      if ((_bind.end - _bind.start | 0) >= 1) {
        const _x = _bind.str.charCodeAt(_bind.start);
        switch (_x) {
          case 43: {
            const _x$2 = new _M0TPC16string10StringView(_bind.str, _bind.start + 1 | 0, _bind.end);
            rest = _x$2;
            ch = _x;
            break _L$2;
          }
          case 45: {
            const _x$3 = new _M0TPC16string10StringView(_bind.str, _bind.start + 1 | 0, _bind.end);
            rest = _x$3;
            ch = _x;
            break _L$2;
          }
        }
      }
      break _L;
    }
    neg_exp = ch === 45;
    s$2 = rest;
  }
  _L$2: {
    const _bind = s$2;
    if ((_bind.end - _bind.start | 0) >= 1) {
      const _x = _bind.str.charCodeAt(_bind.start);
      if (_x >= 48 && _x <= 57) {
        const _bind$2 = _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(s$2, _M0FPC28internal7strconv17parse__scientificN8exp__numS1435, (digit, exp_num) => BigInt.asIntN(64, exp_num) < BigInt.asIntN(64, 65536n) ? BigInt.asUintN(64, BigInt.asUintN(64, 10n * exp_num) + BigInt.asUintN(64, BigInt(digit))) : exp_num);
        const _s = _bind$2._0;
        const _exp_num = _bind$2._1;
        return neg_exp ? { _0: _s, _1: BigInt.asUintN(64, -_exp_num) } : { _0: _s, _1: _exp_num };
      } else {
        break _L$2;
      }
    } else {
      break _L$2;
    }
  }
  return undefined;
}
function _M0FPC28internal7strconv13parse__number(s) {
  let s$2;
  let negative;
  _L: {
    let rest;
    _L$2: {
      if ((s.end - s.start | 0) >= 1) {
        const _x = s.str.charCodeAt(s.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(s.str, s.start + 1 | 0, s.end);
            s$2 = _x$2;
            negative = true;
            break _L;
          }
          case 43: {
            const _x$3 = new _M0TPC16string10StringView(s.str, s.start + 1 | 0, s.end);
            rest = _x$3;
            break _L$2;
          }
          default: {
            rest = s;
            break _L$2;
          }
        }
      } else {
        rest = s;
        break _L$2;
      }
    }
    s$2 = rest;
    negative = false;
    break _L;
  }
  if ((s$2.end - s$2.start | 0) === 0) {
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
  }
  const _bind = _M0FPC28internal7strconv13parse__digits(s$2, 0n);
  const _s = _bind._0;
  const _mantissa = _bind._1;
  const _consumed = _bind._2;
  let mantissa = _mantissa;
  let s$3 = _s;
  let n_digits = _consumed;
  let n_after_dot = 0;
  let exponent = 0n;
  const _bind$2 = s$3;
  if ((_bind$2.end - _bind$2.start | 0) >= 1) {
    const _x = _bind$2.str.charCodeAt(_bind$2.start);
    if (_x === 46) {
      const _x$2 = new _M0TPC16string10StringView(_bind$2.str, _bind$2.start + 1 | 0, _bind$2.end);
      s$3 = _x$2;
      const _bind$3 = _M0FPC28internal7strconv13parse__digits(s$3, mantissa);
      const _new_s = _bind$3._0;
      const _new_mantissa = _bind$3._1;
      const _consumed_digit = _bind$3._2;
      s$3 = _new_s;
      mantissa = _new_mantissa;
      n_after_dot = _consumed_digit;
      exponent = BigInt.asUintN(64, -BigInt.asUintN(64, BigInt(n_after_dot)));
    }
  }
  n_digits = n_digits + n_after_dot | 0;
  if (n_digits === 0) {
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
  }
  let exp_number = 0n;
  let rest;
  _L$2: {
    _L$3: {
      const _bind$3 = s$3;
      if ((_bind$3.end - _bind$3.start | 0) >= 1) {
        const _x = _bind$3.str.charCodeAt(_bind$3.start);
        switch (_x) {
          case 101: {
            const _x$2 = new _M0TPC16string10StringView(_bind$3.str, _bind$3.start + 1 | 0, _bind$3.end);
            rest = _x$2;
            break _L$3;
          }
          case 69: {
            const _x$3 = new _M0TPC16string10StringView(_bind$3.str, _bind$3.start + 1 | 0, _bind$3.end);
            rest = _x$3;
            break _L$3;
          }
        }
      }
      break _L$2;
    }
    const _bind$3 = _M0FPC28internal7strconv17parse__scientific(rest);
    let _bind$4;
    if (_bind$3 === undefined) {
      return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
    } else {
      const _Some = _bind$3;
      _bind$4 = _Some;
    }
    const _new_s = _bind$4._0;
    const _exp_number_val = _bind$4._1;
    s$3 = _new_s;
    exp_number = _exp_number_val;
    exponent = BigInt.asUintN(64, exponent + exp_number);
  }
  const _bind$3 = s$3;
  if ((_bind$3.end - _bind$3.start | 0) === 0) {
    if (n_digits <= 19) {
      return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(new _M0TPC28internal7strconv6Number(exponent, mantissa, negative, false));
    }
    n_digits = n_digits - 19 | 0;
    let many_digits = false;
    let _tmp = s.str;
    let _tmp$2 = s.start;
    let _tmp$3 = s.end;
    _L$3: while (true) {
      const s_str = _tmp;
      const s_start = _tmp$2;
      const s_end = _tmp$3;
      _L$4: {
        let rest$2;
        let ch;
        _L$5: {
          if ((s_end - s_start | 0) >= 1) {
            const _x = s_str.charCodeAt(s_start);
            switch (_x) {
              case 48: {
                const _x$2 = new _M0TPC16string10StringView(s_str, s_start + 1 | 0, s_end);
                rest$2 = _x$2;
                ch = _x;
                break _L$5;
              }
              case 46: {
                const _x$3 = new _M0TPC16string10StringView(s_str, s_start + 1 | 0, s_end);
                rest$2 = _x$3;
                ch = _x;
                break _L$5;
              }
              default: {
                break _L$4;
              }
            }
          } else {
            break _L$4;
          }
        }
        n_digits = n_digits - ((ch - 46 | 0) / 2 | 0) | 0;
        _tmp = rest$2.str;
        _tmp$2 = rest$2.start;
        _tmp$3 = rest$2.end;
        continue;
      }
      break;
    }
    if (n_digits > 0) {
      many_digits = true;
      mantissa = 0n;
      const _bind$4 = _M0FPC28internal7strconv20try__parse__19digits(s, mantissa);
      const _s$2 = _bind$4._0;
      const _new_mantissa = _bind$4._1;
      const _consumed_digit = _bind$4._2;
      mantissa = _new_mantissa;
      let _tmp$4;
      if (BigInt.asUintN(64, mantissa) >= BigInt.asUintN(64, _M0FPC28internal7strconv17min__19digit__int)) {
        _tmp$4 = _consumed_digit;
      } else {
        if (_M0MPC16string6String24char__length__ge_2einner(_s$2.str, 1, _s$2.start, _s$2.end)) {
          const _tmp$5 = _s$2.str;
          const _bind$5 = _M0MPC16string6String29offset__of__nth__char_2einner(_s$2.str, 1, _s$2.start, _s$2.end);
          let _tmp$6;
          if (_bind$5 === undefined) {
            _tmp$6 = _s$2.end;
          } else {
            const _Some = _bind$5;
            _tmp$6 = _Some;
          }
          const _x = new _M0TPC16string10StringView(_tmp$5, _tmp$6, _s$2.end);
          const _bind$6 = _M0FPC28internal7strconv20try__parse__19digits(_x, mantissa);
          const _new_mantissa$2 = _bind$6._1;
          const _consumed_digit$2 = _bind$6._2;
          mantissa = _new_mantissa$2;
          _tmp$4 = _consumed_digit$2;
        } else {
          return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
        }
      }
      exponent = BigInt.asUintN(64, BigInt(_tmp$4));
      exponent = BigInt.asUintN(64, exponent + exp_number);
    }
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(new _M0TPC28internal7strconv6Number(exponent, mantissa, negative, many_digits));
  } else {
    return _M0FPC28internal7strconv11syntax__errGORPC28internal7strconv6NumberE();
  }
}
function _M0FPC28internal7strconv15parse__inf__nan(rest) {
  let pos;
  let rest$2;
  _L: {
    let rest$3;
    _L$2: {
      if ((rest.end - rest.start | 0) >= 1) {
        const _x = rest.str.charCodeAt(rest.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(rest.str, rest.start + 1 | 0, rest.end);
            pos = false;
            rest$2 = _x$2;
            break _L;
          }
          case 43: {
            const _x$3 = new _M0TPC16string10StringView(rest.str, rest.start + 1 | 0, rest.end);
            rest$3 = _x$3;
            break _L$2;
          }
          default: {
            rest$3 = rest;
            break _L$2;
          }
        }
      } else {
        rest$3 = rest;
        break _L$2;
      }
    }
    pos = true;
    rest$2 = rest$3;
    break _L;
  }
  let _cursor_305 = 0;
  const _input_end_307 = rest$2.end - rest$2.start | 0;
  let _accept_state_308 = -1;
  let _match_end_309 = -1;
  let _labelled_block_result;
  _L$2: {
    let _labelled_block_result$2;
    _L$3: {
      if ((_cursor_305 + 2 | 0) < _input_end_307) {
        let _labelled_block_result$3;
        _L$4: {
          let _labelled_block_result$4;
          _L$5: {
            const _next_char_330 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_330 < 79) {
              if (_next_char_330 < 74) {
                if (_next_char_330 < 73) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$3 = undefined;
                  break _L$4;
                }
              } else {
                if (_next_char_330 > 77) {
                  _labelled_block_result$4 = undefined;
                  break _L$5;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            } else {
              if (_next_char_330 > 104) {
                if (_next_char_330 < 110) {
                  if (_next_char_330 < 106) {
                    _labelled_block_result$3 = undefined;
                    break _L$4;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_330 > 110) {
                    _labelled_block_result = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          let _labelled_block_result$5;
          _L$6: {
            const _next_char_328 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_328 < 66) {
              if (_next_char_328 < 65) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$5 = undefined;
                break _L$6;
              }
            } else {
              if (_next_char_328 > 96) {
                if (_next_char_328 < 98) {
                  _labelled_block_result$5 = undefined;
                  break _L$6;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          let _labelled_block_result$6;
          _L$7: {
            const _next_char_326 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_326 < 79) {
              if (_next_char_326 < 78) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$6 = undefined;
                break _L$7;
              }
            } else {
              if (_next_char_326 > 109) {
                if (_next_char_326 < 111) {
                  _labelled_block_result$6 = undefined;
                  break _L$7;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          if (_cursor_305 < _input_end_307) {
            _labelled_block_result = undefined;
            break _L$2;
          } else {
            _accept_state_308 = 0;
            _match_end_309 = _cursor_305;
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        let _labelled_block_result$4;
        _L$5: {
          const _next_char_324 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
          _cursor_305 = _cursor_305 + 1 | 0;
          if (_next_char_324 < 79) {
            if (_next_char_324 < 78) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$4 = undefined;
              break _L$5;
            }
          } else {
            if (_next_char_324 > 109) {
              if (_next_char_324 < 111) {
                _labelled_block_result$4 = undefined;
                break _L$5;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
        }
        let _labelled_block_result$5;
        _L$6: {
          const _next_char_322 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
          _cursor_305 = _cursor_305 + 1 | 0;
          if (_next_char_322 < 71) {
            if (_next_char_322 < 70) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$5 = undefined;
              break _L$6;
            }
          } else {
            if (_next_char_322 > 101) {
              if (_next_char_322 < 103) {
                _labelled_block_result$5 = undefined;
                break _L$6;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
        }
        if (_cursor_305 < _input_end_307) {
          let _labelled_block_result$6;
          _L$7: {
            const _next_char_320 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_320 < 74) {
              if (_next_char_320 < 73) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$6 = undefined;
                break _L$7;
              }
            } else {
              if (_next_char_320 > 104) {
                if (_next_char_320 < 106) {
                  _labelled_block_result$6 = undefined;
                  break _L$7;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          if ((_cursor_305 + 3 | 0) < _input_end_307) {
            let _labelled_block_result$7;
            _L$8: {
              const _next_char_318 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_318 < 79) {
                if (_next_char_318 < 78) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$7 = undefined;
                  break _L$8;
                }
              } else {
                if (_next_char_318 > 109) {
                  if (_next_char_318 < 111) {
                    _labelled_block_result$7 = undefined;
                    break _L$8;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$8;
            _L$9: {
              const _next_char_316 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_316 < 74) {
                if (_next_char_316 < 73) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$8 = undefined;
                  break _L$9;
                }
              } else {
                if (_next_char_316 > 104) {
                  if (_next_char_316 < 106) {
                    _labelled_block_result$8 = undefined;
                    break _L$9;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$9;
            _L$10: {
              const _next_char_314 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_314 < 85) {
                if (_next_char_314 < 84) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$9 = undefined;
                  break _L$10;
                }
              } else {
                if (_next_char_314 > 115) {
                  if (_next_char_314 < 117) {
                    _labelled_block_result$9 = undefined;
                    break _L$10;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$10;
            _L$11: {
              const _next_char_312 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_312 < 90) {
                if (_next_char_312 < 89) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$10 = undefined;
                  break _L$11;
                }
              } else {
                if (_next_char_312 > 120) {
                  if (_next_char_312 < 122) {
                    _labelled_block_result$10 = undefined;
                    break _L$11;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            if (_cursor_305 < _input_end_307) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$2 = undefined;
              break _L$3;
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        } else {
          _labelled_block_result$2 = undefined;
          break _L$3;
        }
      } else {
        _labelled_block_result = undefined;
        break _L$2;
      }
    }
    _accept_state_308 = 1;
    _match_end_309 = _cursor_305;
    _labelled_block_result = undefined;
    break _L$2;
  }
  const _bind = _accept_state_308;
  switch (_bind) {
    case 0: {
      return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double14not__a__number);
    }
    case 1: {
      return pos ? new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double8infinity) : new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double13neg__infinity);
    }
    default: {
      return _M0FPC28internal7strconv11syntax__errGdE();
    }
  }
}
function _M0FPC28internal7strconv12checked__mul(a, b) {
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 0n) || BigInt.asUintN(64, b) === BigInt.asUintN(64, 0n)) {
    return _M0FPC28internal7strconv12checked__mulN6constrS1563;
  }
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 1n)) {
    return b;
  }
  if (BigInt.asUintN(64, b) === BigInt.asUintN(64, 1n)) {
    return a;
  }
  if ($i64_clz(b) === 0 || $i64_clz(a) === 0) {
    return undefined;
  }
  if (b === 0n) {
    $panic();
  }
  const quotient = BigInt.asUintN(64, BigInt.asUintN(64, 18446744073709551615n) / BigInt.asUintN(64, b));
  if (BigInt.asUintN(64, a) > BigInt.asUintN(64, quotient)) {
    return undefined;
  }
  return BigInt.asUintN(64, a * b);
}
function _M0FPC28internal7strconv17check__underscore(str) {
  if (_M0MPC16string10StringView20contains__code__unit(str, 95)) {
    let rest;
    if ((str.end - str.start | 0) >= 1) {
      const _x = str.str.charCodeAt(str.start);
      switch (_x) {
        case 43: {
          const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          rest = _x$2;
          break;
        }
        case 45: {
          const _x$3 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          rest = _x$3;
          break;
        }
        default: {
          rest = str;
        }
      }
    } else {
      rest = str;
    }
    let rest$2;
    let allow_underscore;
    let hex;
    _L: {
      let _cursor_223 = 0;
      const _input_end_225 = rest.end - rest.start | 0;
      let _accept_state_226 = -1;
      let _match_end_227 = -1;
      let _labelled_block_result;
      _L$2: {
        if ((_cursor_223 + 1 | 0) < _input_end_225) {
          if (rest.str.charCodeAt(rest.start + _cursor_223 | 0) === 48) {
            _cursor_223 = _cursor_223 + 1 | 0;
            let _labelled_block_result$2;
            _L$3: {
              let _labelled_block_result$3;
              _L$4: {
                let _labelled_block_result$4;
                _L$5: {
                  const _next_char_229 = rest.str.charCodeAt(rest.start + _cursor_223 | 0);
                  _cursor_223 = _cursor_223 + 1 | 0;
                  if (_next_char_229 < 89) {
                    if (_next_char_229 < 79) {
                      if (_next_char_229 === 66) {
                        _labelled_block_result$2 = undefined;
                        break _L$3;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      if (_next_char_229 > 79) {
                        if (_next_char_229 < 88) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$4 = undefined;
                          break _L$5;
                        }
                      } else {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      }
                    }
                  } else {
                    if (_next_char_229 > 97) {
                      if (_next_char_229 < 112) {
                        if (_next_char_229 < 99) {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        } else {
                          if (_next_char_229 > 110) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        }
                      } else {
                        if (_next_char_229 > 119) {
                          if (_next_char_229 < 121) {
                            _labelled_block_result$4 = undefined;
                            break _L$5;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                }
                _accept_state_226 = 2;
                _match_end_227 = _cursor_223;
                _labelled_block_result = undefined;
                break _L$2;
              }
              _accept_state_226 = 1;
              _match_end_227 = _cursor_223;
              _labelled_block_result = undefined;
              break _L$2;
            }
            _accept_state_226 = 0;
            _match_end_227 = _cursor_223;
            _labelled_block_result = undefined;
            break _L$2;
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        } else {
          _labelled_block_result = undefined;
          break _L$2;
        }
      }
      const _bind = _accept_state_226;
      switch (_bind) {
        case 2: {
          const rest$3 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$3;
          allow_underscore = true;
          hex = true;
          break _L;
        }
        case 1: {
          const rest$4 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$4;
          allow_underscore = true;
          hex = false;
          break _L;
        }
        case 0: {
          const rest$5 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$5;
          allow_underscore = true;
          hex = false;
          break _L;
        }
        default: {
          rest$2 = rest;
          allow_underscore = false;
          hex = false;
          break _L;
        }
      }
    }
    let _tmp = rest$2.str;
    let _tmp$2 = rest$2.start;
    let _tmp$3 = rest$2.end;
    let _tmp$4 = allow_underscore;
    let _tmp$5 = false;
    while (true) {
      const rest_str = _tmp;
      const rest_start = _tmp$2;
      const rest_end = _tmp$3;
      const allow_underscore$2 = _tmp$4;
      const follow_underscore = _tmp$5;
      let rest$3;
      _L$2: {
        _L$3: {
          let rest$4;
          _L$4: {
            _L$5: {
              let rest$5;
              _L$6: {
                let rest$6;
                _L$7: {
                  if ((rest_end - rest_start | 0) === 0) {
                    return true;
                  } else {
                    if ((rest_end - rest_start | 0) === 1) {
                      const _x = rest_str.charCodeAt(rest_start);
                      if (_x === 95) {
                        return false;
                      } else {
                        if (_x >= 48 && _x <= 57) {
                          const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                          rest$6 = _x$2;
                          break _L$7;
                        } else {
                          if (_x >= 97 && _x <= 102) {
                            const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                            if (hex) {
                              rest$5 = _x$2;
                              break _L$6;
                            } else {
                              if (_x === 101) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (follow_underscore === true) {
                                  break _L$3;
                                } else {
                                  rest$3 = _x$2;
                                  break _L$2;
                                }
                              }
                            }
                          } else {
                            if (_x >= 65 && _x <= 70) {
                              const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                              if (hex) {
                                rest$5 = _x$2;
                                break _L$6;
                              } else {
                                if (_x === 69) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (follow_underscore === true) {
                                    break _L$3;
                                  } else {
                                    rest$3 = _x$2;
                                    break _L$2;
                                  }
                                }
                              }
                            } else {
                              if (_x === 46) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (_x === 43) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (_x === 45) {
                                    if (follow_underscore === true) {
                                      break _L$5;
                                    } else {
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                      rest$4 = _x$2;
                                      break _L$4;
                                    }
                                  } else {
                                    if (follow_underscore === true) {
                                      break _L$3;
                                    } else {
                                      const _bind = _M0MPC16string6String29offset__of__nth__char_2einner(rest_str, 1, rest_start, rest_end);
                                      let _tmp$6;
                                      if (_bind === undefined) {
                                        _tmp$6 = rest_end;
                                      } else {
                                        const _Some = _bind;
                                        _tmp$6 = _Some;
                                      }
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, _tmp$6, rest_end);
                                      rest$3 = _x$2;
                                      break _L$2;
                                    }
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                    } else {
                      const _x = rest_str.charCodeAt(rest_start);
                      if (_x === 95) {
                        if (allow_underscore$2 === false) {
                          return false;
                        } else {
                          const _bind = rest_start + 1 | 0;
                          _tmp$2 = _bind;
                          _tmp$4 = false;
                          _tmp$5 = true;
                          continue;
                        }
                      } else {
                        if (_x >= 48 && _x <= 57) {
                          const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                          rest$6 = _x$2;
                          break _L$7;
                        } else {
                          if (_x >= 97 && _x <= 102) {
                            const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                            if (hex) {
                              rest$5 = _x$2;
                              break _L$6;
                            } else {
                              if (_x === 101) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (follow_underscore === true) {
                                  break _L$3;
                                } else {
                                  rest$3 = _x$2;
                                  break _L$2;
                                }
                              }
                            }
                          } else {
                            if (_x >= 65 && _x <= 70) {
                              const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                              if (hex) {
                                rest$5 = _x$2;
                                break _L$6;
                              } else {
                                if (_x === 69) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (follow_underscore === true) {
                                    break _L$3;
                                  } else {
                                    rest$3 = _x$2;
                                    break _L$2;
                                  }
                                }
                              }
                            } else {
                              if (_x === 46) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (_x === 43) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (_x === 45) {
                                    if (follow_underscore === true) {
                                      break _L$5;
                                    } else {
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                      rest$4 = _x$2;
                                      break _L$4;
                                    }
                                  } else {
                                    if (follow_underscore === true) {
                                      break _L$3;
                                    } else {
                                      const _bind = _M0MPC16string6String29offset__of__nth__char_2einner(rest_str, 1, rest_start, rest_end);
                                      let _tmp$6;
                                      if (_bind === undefined) {
                                        _tmp$6 = rest_end;
                                      } else {
                                        const _Some = _bind;
                                        _tmp$6 = _Some;
                                      }
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, _tmp$6, rest_end);
                                      rest$3 = _x$2;
                                      break _L$2;
                                    }
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
                _tmp = rest$6.str;
                _tmp$2 = rest$6.start;
                _tmp$3 = rest$6.end;
                _tmp$4 = true;
                _tmp$5 = false;
                continue;
              }
              _tmp = rest$5.str;
              _tmp$2 = rest$5.start;
              _tmp$3 = rest$5.end;
              _tmp$4 = true;
              _tmp$5 = false;
              continue;
            }
            return false;
          }
          _tmp = rest$4.str;
          _tmp$2 = rest$4.start;
          _tmp$3 = rest$4.end;
          _tmp$4 = false;
          _tmp$5 = false;
          continue;
        }
        return false;
      }
      _tmp = rest$3.str;
      _tmp$2 = rest$3.start;
      _tmp$3 = rest$3.end;
      _tmp$4 = false;
      _tmp$5 = false;
      continue;
    }
  } else {
    return true;
  }
}
function _M0FPC28internal7strconv14eisel__umul128(a, b) {
  const a_lo = BigInt.asUintN(64, a & 4294967295n);
  const a_hi = BigInt.asUintN(64, BigInt.asUintN(64, a) >> BigInt(32 & 63));
  const b_lo = BigInt.asUintN(64, b & 4294967295n);
  const b_hi = BigInt.asUintN(64, BigInt.asUintN(64, b) >> BigInt(32 & 63));
  const x = BigInt.asUintN(64, a_lo * b_lo);
  const y = BigInt.asUintN(64, BigInt.asUintN(64, a_hi * b_lo) + BigInt.asUintN(64, BigInt.asUintN(64, x) >> BigInt(32 & 63)));
  const z = BigInt.asUintN(64, BigInt.asUintN(64, a_lo * b_hi) + BigInt.asUintN(64, y & 4294967295n));
  const hi = BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, a_hi * b_hi) + BigInt.asUintN(64, BigInt.asUintN(64, y) >> BigInt(32 & 63))) + BigInt.asUintN(64, BigInt.asUintN(64, z) >> BigInt(32 & 63)));
  return new _M0TPC28internal7strconv12EiselProduct(BigInt.asUintN(64, a * b), hi);
}
function _M0FPC28internal7strconv20try__eisel__lemire64(mantissa, exponent, negative) {
  if (BigInt.asUintN(64, mantissa) === BigInt.asUintN(64, 0n)) {
    return negative ? $i64_reinterpret_f64(9223372036854775808n) : 0;
  }
  if (BigInt.asIntN(64, exponent) < BigInt.asIntN(64, 18446744073709551268n) || BigInt.asIntN(64, exponent) > BigInt.asIntN(64, 347n)) {
    return _M0FPC16double14not__a__number;
  }
  const exponent$2 = Number(BigInt.asIntN(32, exponent)) | 0;
  const table_index = Math.imul(exponent$2 - -348 | 0, 2) | 0;
  const pow_hi = table_index >>> 0 < _M0FPC28internal7strconv27eisel__lemire__pow10__table.length ? _M0FPC28internal7strconv27eisel__lemire__pow10__table[table_index] : $oob();
  const _p = table_index + 1 | 0;
  const pow_lo = _p >>> 0 < _M0FPC28internal7strconv27eisel__lemire__pow10__table.length ? _M0FPC28internal7strconv27eisel__lemire__pow10__table[_p] : $oob();
  const pow_exp2 = 1 + (Math.imul(exponent$2, 108853) >> 15) | 0;
  const leading_zeros = $i64_clz(mantissa);
  const normalized = BigInt.asUintN(64, mantissa << BigInt(leading_zeros & 63));
  let result_exp2 = ((pow_exp2 + 63 | 0) + 1023 | 0) - leading_zeros | 0;
  const product = _M0FPC28internal7strconv14eisel__umul128(normalized, pow_hi);
  let product_hi = product.hi;
  let product_lo = product.lo;
  if (BigInt.asUintN(64, BigInt.asUintN(64, product_hi & 511n)) === BigInt.asUintN(64, 511n) && BigInt.asUintN(64, BigInt.asUintN(64, product_lo + normalized)) < BigInt.asUintN(64, normalized)) {
    const wider = _M0FPC28internal7strconv14eisel__umul128(normalized, pow_lo);
    let merged_hi = product_hi;
    const merged_lo = BigInt.asUintN(64, product_lo + wider.hi);
    if (BigInt.asUintN(64, merged_lo) < BigInt.asUintN(64, product_lo)) {
      merged_hi = BigInt.asUintN(64, merged_hi + 1n);
    }
    if (BigInt.asUintN(64, BigInt.asUintN(64, merged_hi & 511n)) === BigInt.asUintN(64, 511n) && (BigInt.asUintN(64, BigInt.asUintN(64, merged_lo + 1n)) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, BigInt.asUintN(64, wider.lo + normalized)) < BigInt.asUintN(64, normalized))) {
      return _M0FPC16double14not__a__number;
    }
    product_hi = merged_hi;
    product_lo = merged_lo;
  }
  const top_bit = Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, product_hi) >> BigInt(63 & 63)))) | 0;
  let result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, product_hi) >> BigInt(top_bit + 9 & 63));
  result_exp2 = result_exp2 - (1 - top_bit | 0) | 0;
  if (BigInt.asUintN(64, product_lo) === BigInt.asUintN(64, 0n) && (BigInt.asUintN(64, BigInt.asUintN(64, product_hi & 511n)) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa & 3n)) === BigInt.asUintN(64, 1n))) {
    return _M0FPC16double14not__a__number;
  }
  result_mantissa = BigInt.asUintN(64, result_mantissa + BigInt.asUintN(64, result_mantissa & 1n));
  result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(1 & 63));
  if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(53 & 63))) > BigInt.asUintN(64, 0n)) {
    result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(1 & 63));
    result_exp2 = result_exp2 + 1 | 0;
  }
  if (result_exp2 <= 0 || result_exp2 >= 2047) {
    return _M0FPC16double14not__a__number;
  }
  const exponent_bits = BigInt.asUintN(64, BigInt.asUintN(64, BigInt(result_exp2 >>> 0)) << BigInt(52 & 63));
  let result_bits = BigInt.asUintN(64, exponent_bits | BigInt.asUintN(64, result_mantissa & 4503599627370495n));
  if (negative) {
    result_bits = BigInt.asUintN(64, result_bits | 9223372036854775808n);
  }
  return $i64_reinterpret_f64(result_bits);
}
function _M0MPC28internal7strconv7Decimal9new__priv() {
  return new _M0TPC28internal7strconv7Decimal($makebytes(800, 0), 0, 0, false, false, 0);
}
function _M0MPC28internal7strconv7Decimal4trim(self) {
  while (true) {
    let _tmp;
    if (self.digits_num > 0) {
      const _tmp$2 = self.digits;
      const _tmp$3 = self.digits_num - 1 | 0;
      _tmp = (_tmp$3 >>> 0 < _tmp$2.length ? _tmp$2[_tmp$3] : $oob()) === 0;
    } else {
      _tmp = false;
    }
    if (_tmp) {
      self.digits_num = self.digits_num - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (self.digits_num === 0) {
    self.decimal_point = 0;
    return;
  } else {
    return;
  }
}
function _M0FPC28internal7strconv26parse__decimal__from__view(str) {
  const d = _M0MPC28internal7strconv7Decimal9new__priv();
  let has_dp = false;
  let has_digits = false;
  let rest;
  _L: {
    _L$2: {
      if ((str.end - str.start | 0) >= 1) {
        const _x = str.str.charCodeAt(str.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            d.negative = true;
            rest = _x$2;
            break;
          }
          case 43: {
            rest = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            break;
          }
          default: {
            break _L$2;
          }
        }
      } else {
        break _L$2;
      }
      break _L;
    }
    rest = str;
  }
  let rest$2;
  let _tmp = rest;
  while (true) {
    const rest$3 = _tmp;
    let rest$4;
    _L$2: {
      _L$3: {
        if ((rest$3.end - rest$3.start | 0) >= 1) {
          const _x = rest$3.str.charCodeAt(rest$3.start);
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
            _tmp = _x$2;
            continue;
          } else {
            if (_x === 46) {
              const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
              if (!has_dp) {
                has_dp = true;
                d.decimal_point = d.digits_num;
                _tmp = _x$2;
                continue;
              } else {
                const _bind = _M0FPC28internal7strconv11syntax__errGuE();
                if (_bind.$tag === 1) {
                  const _ok = _bind;
                  _ok._0;
                } else {
                  return _bind;
                }
              }
            } else {
              if (_x >= 48 && _x <= 57) {
                const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
                has_digits = true;
                if (_x === 48 && d.digits_num === 0) {
                  d.decimal_point = d.decimal_point - 1 | 0;
                  _tmp = _x$2;
                  continue;
                }
                if (d.digits_num < d.digits.length) {
                  const _tmp$2 = d.digits;
                  const _tmp$3 = d.digits_num;
                  if (_tmp$3 >>> 0 < _tmp$2.length) {
                    _tmp$2[_tmp$3] = (_x - 48 | 0) & 255;
                  } else {
                    $oob();
                  }
                  d.digits_num = d.digits_num + 1 | 0;
                } else {
                  if (!has_dp) {
                    d.overflowed = d.overflowed + 1 | 0;
                  }
                  if (_x !== 48) {
                    d.truncated = true;
                  }
                }
                _tmp = _x$2;
                continue;
              } else {
                rest$4 = rest$3;
                break _L$3;
              }
            }
          }
        } else {
          rest$4 = rest$3;
          break _L$3;
        }
        break _L$2;
      }
      rest$2 = rest$4;
      break;
    }
    continue;
  }
  if (has_digits) {
    if (!has_dp) {
      d.decimal_point = d.digits_num;
    }
    let rest$3;
    let rest$4;
    _L$2: {
      _L$3: {
        if ((rest$2.end - rest$2.start | 0) >= 1) {
          const _x = rest$2.str.charCodeAt(rest$2.start);
          switch (_x) {
            case 101: {
              const _x$2 = new _M0TPC16string10StringView(rest$2.str, rest$2.start + 1 | 0, rest$2.end);
              rest$4 = _x$2;
              break _L$3;
            }
            case 69: {
              const _x$3 = new _M0TPC16string10StringView(rest$2.str, rest$2.start + 1 | 0, rest$2.end);
              rest$4 = _x$3;
              break _L$3;
            }
            default: {
              rest$3 = rest$2;
            }
          }
        } else {
          rest$3 = rest$2;
        }
        break _L$2;
      }
      let exp_sign = 1;
      let rest$5;
      if ((rest$4.end - rest$4.start | 0) >= 1) {
        const _x = rest$4.str.charCodeAt(rest$4.start);
        switch (_x) {
          case 43: {
            rest$5 = new _M0TPC16string10StringView(rest$4.str, rest$4.start + 1 | 0, rest$4.end);
            break;
          }
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(rest$4.str, rest$4.start + 1 | 0, rest$4.end);
            exp_sign = -1;
            rest$5 = _x$2;
            break;
          }
          default: {
            rest$5 = rest$4;
          }
        }
      } else {
        rest$5 = rest$4;
      }
      _L$4: {
        _L$5: {
          if ((rest$5.end - rest$5.start | 0) >= 1) {
            const _x = rest$5.str.charCodeAt(rest$5.start);
            if (_x >= 48 && _x <= 57) {
              const effective_dp = d.decimal_point + d.overflowed | 0;
              const exp_limit = exp_sign > 0 ? (effective_dp < 311 ? 311 - effective_dp | 0 : 0) : effective_dp > -331 ? effective_dp + 331 | 0 : 0;
              let exp = 0;
              let rest$6;
              let _tmp$2 = rest$5;
              while (true) {
                const rest$7 = _tmp$2;
                let rest$8;
                _L$6: {
                  if ((rest$7.end - rest$7.start | 0) >= 1) {
                    const _x$2 = rest$7.str.charCodeAt(rest$7.start);
                    if (_x$2 === 95) {
                      const _x$3 = new _M0TPC16string10StringView(rest$7.str, rest$7.start + 1 | 0, rest$7.end);
                      _tmp$2 = _x$3;
                      continue;
                    } else {
                      if (_x$2 >= 48 && _x$2 <= 57) {
                        const _x$3 = new _M0TPC16string10StringView(rest$7.str, rest$7.start + 1 | 0, rest$7.end);
                        if (exp < exp_limit) {
                          exp = (Math.imul(exp, 10) | 0) + (_x$2 - 48 | 0) | 0;
                          if (exp > exp_limit) {
                            exp = exp_limit;
                          }
                        }
                        _tmp$2 = _x$3;
                        continue;
                      } else {
                        rest$8 = rest$7;
                        break _L$6;
                      }
                    }
                  } else {
                    rest$8 = rest$7;
                    break _L$6;
                  }
                }
                rest$6 = rest$8;
                break;
              }
              d.decimal_point = d.decimal_point + (Math.imul(exp_sign, exp) | 0) | 0;
              rest$3 = rest$6;
            } else {
              break _L$5;
            }
          } else {
            break _L$5;
          }
          break _L$4;
        }
        const _bind = _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
        if (_bind.$tag === 1) {
          const _ok = _bind;
          rest$3 = _ok._0;
        } else {
          return _bind;
        }
      }
    }
    if ((rest$3.end - rest$3.start | 0) === 0) {
      _M0MPC28internal7strconv7Decimal4trim(d);
      return new _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok(d);
    } else {
      return _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
    }
  } else {
    return _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
  }
}
function _M0FPC28internal7strconv20parse__decimal__priv(str) {
  return _M0FPC28internal7strconv26parse__decimal__from__view(str);
}
function _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, negative) {
  const biased_exp = exponent - _M0FPC28internal7strconv12double__info.bias | 0;
  let bits = BigInt.asUintN(64, mantissa & BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)) - 1n));
  const exp_bits = BigInt.asUintN(64, BigInt(biased_exp & ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)));
  bits = BigInt.asUintN(64, bits | BigInt.asUintN(64, exp_bits << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)));
  if (negative) {
    bits = BigInt.asUintN(64, bits | BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)) << BigInt(_M0FPC28internal7strconv12double__info.exponent_bits & 63)));
  }
  return bits;
}
function _M0MPC28internal7strconv7Decimal17should__round__up(self, d) {
  if (d < 0 || d >= self.digits_num) {
    return false;
  }
  let _tmp;
  const _tmp$2 = self.digits;
  if ((d >>> 0 < _tmp$2.length ? _tmp$2[d] : $oob()) === 5) {
    _tmp = (d + 1 | 0) === self.digits_num;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    if (self.truncated) {
      return true;
    }
    let _tmp$3;
    if (d > 0) {
      const _tmp$4 = self.digits;
      const _tmp$5 = d - 1 | 0;
      _tmp$3 = ((_tmp$5 >>> 0 < _tmp$4.length ? _tmp$4[_tmp$5] : $oob()) % 2 | 0) !== 0;
    } else {
      _tmp$3 = false;
    }
    return _tmp$3;
  }
  const _tmp$3 = self.digits;
  return (d >>> 0 < _tmp$3.length ? _tmp$3[d] : $oob()) >= 5;
}
function _M0MPC28internal7strconv7Decimal16rounded__integer(self) {
  if (self.decimal_point > 20) {
    return 18446744073709551615n;
  }
  let _tmp = 0n;
  let _tmp$2 = 0;
  while (true) {
    const n = _tmp;
    const i = _tmp$2;
    if (i < self.decimal_point && i < self.digits_num) {
      const _tmp$3 = BigInt.asUintN(64, n * 10n);
      const _tmp$4 = self.digits;
      const _p = i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob();
      _tmp = BigInt.asUintN(64, _tmp$3 + BigInt.asUintN(64, BigInt(_p)));
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      let n$2;
      let _tmp$3 = n;
      let _tmp$4 = i;
      while (true) {
        const n$3 = _tmp$3;
        const i$2 = _tmp$4;
        if (i$2 < self.decimal_point) {
          _tmp$3 = BigInt.asUintN(64, n$3 * 10n);
          _tmp$4 = i$2 + 1 | 0;
          continue;
        } else {
          n$2 = n$3;
          break;
        }
      }
      return _M0MPC28internal7strconv7Decimal17should__round__up(self, self.decimal_point) ? BigInt.asUintN(64, n$2 + 1n) : n$2;
    }
  }
}
function _M0MPC28internal7strconv7Decimal11new__digits(self, s) {
  const new_digits = (s >>> 0 < _M0FPC28internal7strconv19left__shift__cheats.length ? _M0FPC28internal7strconv19left__shift__cheats[s] : $oob())._0;
  const cheat_num = (s >>> 0 < _M0FPC28internal7strconv19left__shift__cheats.length ? _M0FPC28internal7strconv19left__shift__cheats[s] : $oob())._1;
  const _bind = cheat_num.length;
  let less;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      const code_unit = cheat_num.charCodeAt(i);
      if (i >= self.digits_num) {
        less = true;
        break;
      }
      const d = code_unit - 48 | 0;
      const _tmp$2 = self.digits;
      if ((i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob()) !== d) {
        const _tmp$3 = self.digits;
        less = (i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob()) < d;
        break;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      less = false;
      break;
    }
  }
  return less ? new_digits - 1 | 0 : new_digits;
}
function _M0MPC28internal7strconv7Decimal11left__shift(self, s) {
  const new_digits = _M0MPC28internal7strconv7Decimal11new__digits(self, s);
  let read_index = self.digits_num - 1 | 0;
  let write_index = self.digits_num + new_digits | 0;
  let acc = 0n;
  while (true) {
    if (read_index >= 0) {
      const _tmp = self.digits;
      const _tmp$2 = read_index;
      const _p = _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
      const d = BigInt.asUintN(64, BigInt(_p));
      acc = BigInt.asUintN(64, acc + BigInt.asUintN(64, d << BigInt(s & 63)));
      if (10n === 0n) {
        $panic();
      }
      const quo = BigInt.asUintN(64, BigInt.asIntN(64, acc) / BigInt.asIntN(64, 10n));
      const rem = Number(BigInt.asIntN(32, BigInt.asUintN(64, acc - BigInt.asUintN(64, quo * 10n)))) | 0;
      write_index = write_index - 1 | 0;
      if (write_index < self.digits.length) {
        const _tmp$3 = self.digits;
        const _tmp$4 = write_index;
        if (_tmp$4 >>> 0 < _tmp$3.length) {
          _tmp$3[_tmp$4] = rem & 255;
        } else {
          $oob();
        }
      } else {
        if (rem !== 0) {
          self.truncated = true;
        }
      }
      acc = quo;
      read_index = read_index - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    if (BigInt.asIntN(64, acc) > BigInt.asIntN(64, 0n)) {
      if (10n === 0n) {
        $panic();
      }
      const quo = BigInt.asUintN(64, BigInt.asIntN(64, acc) / BigInt.asIntN(64, 10n));
      const rem = Number(BigInt.asIntN(32, BigInt.asUintN(64, acc - BigInt.asUintN(64, 10n * quo)))) | 0;
      write_index = write_index - 1 | 0;
      if (write_index < self.digits.length) {
        const _tmp = self.digits;
        const _tmp$2 = write_index;
        if (_tmp$2 >>> 0 < _tmp.length) {
          _tmp[_tmp$2] = rem & 255;
        } else {
          $oob();
        }
      } else {
        if (rem !== 0) {
          self.truncated = true;
        }
      }
      acc = quo;
      continue;
    } else {
      break;
    }
  }
  self.digits_num = self.digits_num + new_digits | 0;
  if (self.digits_num > self.digits.length) {
    self.digits_num = self.digits.length;
  }
  self.decimal_point = self.decimal_point + new_digits | 0;
  _M0MPC28internal7strconv7Decimal4trim(self);
}
function _M0MPC28internal7strconv7Decimal12right__shift(self, s) {
  let read_index = 0;
  let write_index = 0;
  let acc = 0n;
  while (true) {
    if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63))) === BigInt.asUintN(64, 0n)) {
      if (read_index >= self.digits_num) {
        while (true) {
          if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63))) === BigInt.asUintN(64, 0n)) {
            acc = BigInt.asUintN(64, acc * 10n);
            read_index = read_index + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        break;
      }
      const _tmp = self.digits;
      const _tmp$2 = read_index;
      const d = _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
      acc = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(d)));
      read_index = read_index + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  self.decimal_point = self.decimal_point - (read_index - 1 | 0) | 0;
  const mask = BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(s & 63)) - 1n);
  while (true) {
    if (read_index < self.digits_num) {
      const out = BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63));
      const _tmp = self.digits;
      const _tmp$2 = write_index;
      if (_tmp$2 >>> 0 < _tmp.length) {
        _tmp[_tmp$2] = (Number(BigInt.asIntN(32, out)) | 0) & 255;
      } else {
        $oob();
      }
      write_index = write_index + 1 | 0;
      acc = BigInt.asUintN(64, acc & mask);
      const _tmp$3 = self.digits;
      const _tmp$4 = read_index;
      const d = _tmp$4 >>> 0 < _tmp$3.length ? _tmp$3[_tmp$4] : $oob();
      acc = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(d)));
      read_index = read_index + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    if (BigInt.asUintN(64, acc) > BigInt.asUintN(64, 0n)) {
      const out = BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63));
      if (write_index < self.digits.length) {
        const _tmp = self.digits;
        const _tmp$2 = write_index;
        if (_tmp$2 >>> 0 < _tmp.length) {
          _tmp[_tmp$2] = (Number(BigInt.asIntN(32, out)) | 0) & 255;
        } else {
          $oob();
        }
        write_index = write_index + 1 | 0;
      } else {
        if (BigInt.asUintN(64, out) > BigInt.asUintN(64, 0n)) {
          self.truncated = true;
        }
      }
      acc = BigInt.asUintN(64, acc & mask);
      acc = BigInt.asUintN(64, acc * 10n);
      continue;
    } else {
      break;
    }
  }
  self.digits_num = write_index;
  _M0MPC28internal7strconv7Decimal4trim(self);
}
function _M0MPC28internal7strconv7Decimal11shift__priv(self, s) {
  if (self.digits_num === 0) {
    return undefined;
  }
  let s$2 = s;
  if (s$2 > 0) {
    while (true) {
      if (s$2 > 59) {
        _M0MPC28internal7strconv7Decimal11left__shift(self, 59);
        s$2 = s$2 - 59 | 0;
        continue;
      } else {
        break;
      }
    }
    _M0MPC28internal7strconv7Decimal11left__shift(self, s$2);
  }
  if (s$2 < 0) {
    while (true) {
      if (s$2 < -59) {
        _M0MPC28internal7strconv7Decimal12right__shift(self, 59);
        s$2 = s$2 + 59 | 0;
        continue;
      } else {
        break;
      }
    }
    _M0MPC28internal7strconv7Decimal12right__shift(self, -s$2 | 0);
    return;
  } else {
    return;
  }
}
function _M0MPC28internal7strconv7Decimal16to__double__priv(self) {
  let exponent = 0;
  let mantissa = 0n;
  const effective_dp = self.decimal_point + self.overflowed | 0;
  if (self.digits_num === 0 || effective_dp < -330) {
    mantissa = 0n;
    exponent = _M0FPC28internal7strconv12double__info.bias;
    const bits = _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, self.negative);
    return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok($i64_reinterpret_f64(bits));
  }
  if (self.decimal_point > 310) {
    const _bind = _M0FPC28internal7strconv10range__errGuE();
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _ok._0;
    } else {
      return _bind;
    }
  }
  self.decimal_point = self.decimal_point + self.overflowed | 0;
  while (true) {
    if (self.decimal_point > 0) {
      let n;
      if (self.decimal_point >= _M0FPC28internal7strconv6powtab.length) {
        n = 60;
      } else {
        const _p = self.decimal_point;
        n = _p >>> 0 < _M0FPC28internal7strconv6powtab.length ? _M0FPC28internal7strconv6powtab[_p] : $oob();
      }
      _M0MPC28internal7strconv7Decimal11shift__priv(self, -n | 0);
      exponent = exponent + n | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    let _tmp;
    if (self.decimal_point < 0) {
      _tmp = true;
    } else {
      let _tmp$2;
      if (self.decimal_point === 0) {
        const _tmp$3 = self.digits;
        _tmp$2 = (0 >>> 0 < _tmp$3.length ? _tmp$3[0] : $oob()) < 5;
      } else {
        _tmp$2 = false;
      }
      _tmp = _tmp$2;
    }
    if (_tmp) {
      let n;
      if ((-self.decimal_point | 0) >= _M0FPC28internal7strconv6powtab.length) {
        n = 60;
      } else {
        const _p = -self.decimal_point | 0;
        n = _p >>> 0 < _M0FPC28internal7strconv6powtab.length ? _M0FPC28internal7strconv6powtab[_p] : $oob();
      }
      _M0MPC28internal7strconv7Decimal11shift__priv(self, n);
      exponent = exponent - n | 0;
      continue;
    } else {
      break;
    }
  }
  exponent = exponent - 1 | 0;
  if (exponent < (_M0FPC28internal7strconv12double__info.bias + 1 | 0)) {
    const n = (_M0FPC28internal7strconv12double__info.bias + 1 | 0) - exponent | 0;
    _M0MPC28internal7strconv7Decimal11shift__priv(self, -n | 0);
    exponent = exponent + n | 0;
  }
  if ((exponent - _M0FPC28internal7strconv12double__info.bias | 0) >= ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)) {
    const _bind = _M0FPC28internal7strconv10range__errGuE();
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _ok._0;
    } else {
      return _bind;
    }
  }
  _M0MPC28internal7strconv7Decimal11shift__priv(self, _M0FPC28internal7strconv12double__info.mantissa_bits + 1 | 0);
  mantissa = _M0MPC28internal7strconv7Decimal16rounded__integer(self);
  if (BigInt.asUintN(64, mantissa) === BigInt.asUintN(64, BigInt.asUintN(64, 2n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)))) {
    mantissa = BigInt.asUintN(64, BigInt.asIntN(64, mantissa) >> BigInt(1 & 63));
    exponent = exponent + 1 | 0;
    if ((exponent - _M0FPC28internal7strconv12double__info.bias | 0) >= ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)) {
      const _bind = _M0FPC28internal7strconv10range__errGuE();
      if (_bind.$tag === 1) {
        const _ok = _bind;
        _ok._0;
      } else {
        return _bind;
      }
    }
  }
  if (BigInt.asUintN(64, BigInt.asUintN(64, mantissa & BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)))) === BigInt.asUintN(64, 0n)) {
    exponent = _M0FPC28internal7strconv12double__info.bias;
  }
  const bits = _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, self.negative);
  return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok($i64_reinterpret_f64(bits));
}
function _M0FPC28internal7strconv17pow10__fast__path(exponent) {
  const _p = exponent & 31;
  return _p >>> 0 < _M0FPC28internal7strconv5table.length ? _M0FPC28internal7strconv5table[_p] : $oob();
}
function _M0MPC28internal7strconv6Number14is__fast__path(self) {
  return BigInt.asIntN(64, _M0FPC28internal7strconv25min__exponent__fast__path) <= BigInt.asIntN(64, self.exponent) && (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, _M0FPC28internal7strconv36max__exponent__disguised__fast__path) && (BigInt.asUintN(64, self.mantissa) <= BigInt.asUintN(64, _M0FPC28internal7strconv25max__mantissa__fast__path) && !self.many_digits));
}
function _M0MPC28internal7strconv6Number15try__fast__path(self) {
  if (_M0MPC28internal7strconv6Number14is__fast__path(self)) {
    let value;
    if (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, _M0FPC28internal7strconv25max__exponent__fast__path)) {
      const value$2 = $f64_convert_i64_u(BigInt.asUintN(64, self.mantissa));
      value = BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 0n) ? value$2 / _M0FPC28internal7strconv17pow10__fast__path(-(Number(BigInt.asIntN(32, self.exponent)) | 0) | 0) : value$2 * _M0FPC28internal7strconv17pow10__fast__path(Number(BigInt.asIntN(32, self.exponent)) | 0);
    } else {
      const shift = BigInt.asUintN(64, self.exponent - _M0FPC28internal7strconv25max__exponent__fast__path);
      const _tmp = self.mantissa;
      const _p = Number(BigInt.asIntN(32, shift)) | 0;
      const _bind = _M0FPC28internal7strconv12checked__mul(_tmp, _p >>> 0 < _M0FPC28internal7strconv10int__pow10.length ? _M0FPC28internal7strconv10int__pow10[_p] : $oob());
      if (_bind === undefined) {
        return _M0DTPC16option6OptionGdE4None__;
      } else {
        const _Some = _bind;
        const _mantissa = _Some;
        if (BigInt.asUintN(64, _mantissa) > BigInt.asUintN(64, _M0FPC28internal7strconv25max__mantissa__fast__path)) {
          return _M0DTPC16option6OptionGdE4None__;
        }
        value = $f64_convert_i64_u(BigInt.asUintN(64, _mantissa)) * _M0FPC28internal7strconv17pow10__fast__path(Number(BigInt.asIntN(32, _M0FPC28internal7strconv25max__exponent__fast__path)) | 0);
      }
    }
    return new _M0DTPC16option6OptionGdE4Some(self.negative ? -value : value);
  } else {
    return _M0DTPC16option6OptionGdE4None__;
  }
}
function _M0FPC28internal7strconv13parse__double(str) {
  if (!((str.end - str.start | 0) === 0)) {
    if (_M0FPC28internal7strconv17check__underscore(str)) {
      const _bind = _M0FPC28internal7strconv13parse__number(str);
      let _bind$2;
      if (_bind.$tag === 1) {
        const _ok = _bind;
        _bind$2 = _ok._0;
      } else {
        return _bind;
      }
      if (_bind$2 === undefined) {
        return _M0FPC28internal7strconv15parse__inf__nan(str);
      } else {
        const _Some = _bind$2;
        const _num = _Some;
        const _bind$3 = _M0MPC28internal7strconv6Number15try__fast__path(_num);
        if (_bind$3.$tag === 1) {
          const _Some$2 = _bind$3;
          const _value = _Some$2._0;
          return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_value);
        } else {
          const fast = _num.many_digits ? _M0FPC16double14not__a__number : _M0FPC28internal7strconv20try__eisel__lemire64(_num.mantissa, _num.exponent, _num.negative);
          if (fast !== fast) {
            const _bind$4 = _M0FPC28internal7strconv20parse__decimal__priv(str);
            let _tmp;
            if (_bind$4.$tag === 1) {
              const _ok = _bind$4;
              _tmp = _ok._0;
            } else {
              return _bind$4;
            }
            return _M0MPC28internal7strconv7Decimal16to__double__priv(_tmp);
          } else {
            return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(fast);
          }
        }
      }
    } else {
      return _M0FPC28internal7strconv11syntax__errGdE();
    }
  } else {
    return _M0FPC28internal7strconv11syntax__errGdE();
  }
}
function _M0FPC14json20offset__to__position(input, offset) {
  const _bind = _M0MPC16string10StringView11code__units(input);
  const _bind$2 = _bind.end - _bind.start | 0;
  const _bind$3 = offset < 0 ? 0 : offset > _bind$2 ? _bind$2 : offset;
  const _bind_buf = _bind.buf;
  const _bind_start = _bind.start;
  const _bind_end = _bind$3 + _bind.start | 0;
  const _bind$4 = _bind_end - _bind_start | 0;
  let _tmp = 0;
  let _tmp$2 = 1;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp;
    const line = _tmp$2;
    const column = _tmp$3;
    if (_ < _bind$4) {
      const code_unit = _bind_buf[_bind_start + _ | 0];
      if (code_unit === 10) {
        _tmp = _ + 1 | 0;
        _tmp$2 = line + 1 | 0;
        _tmp$3 = 0;
        continue;
      } else {
        _tmp = _ + 1 | 0;
        _tmp$3 = column + 1 | 0;
        continue;
      }
    } else {
      return new _M0TPC14json8Position(line, column);
    }
  }
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGORPC14json4JsonE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGiE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21lex__skip__whitespace(ctx) {
  const end = ctx.end_offset;
  let _tmp;
  let _tmp$2 = ctx.offset;
  _L: while (true) {
    const offset = _tmp$2;
    if (offset >= end) {
      _tmp = offset;
      break;
    }
    _L$2: {
      const _bind = ctx.input;
      const _bind$2 = _bind.str.charCodeAt(_bind.start + offset | 0);
      switch (_bind$2) {
        case 32: {
          break _L$2;
        }
        case 9: {
          break _L$2;
        }
        case 13: {
          break _L$2;
        }
        case 10: {
          break _L$2;
        }
        default: {
          _tmp = offset;
          break _L;
        }
      }
    }
    _tmp$2 = offset + 1 | 0;
    continue;
  }
  ctx.offset = _tmp;
}
function _M0FPC14json12checked__mul(a, b) {
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 0n) || BigInt.asUintN(64, b) === BigInt.asUintN(64, 0n)) {
    return _M0FPC14json12checked__mulN6constrS1842;
  }
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 1n)) {
    return b;
  }
  if (BigInt.asUintN(64, b) === BigInt.asUintN(64, 1n)) {
    return a;
  }
  if ($i64_clz(b) === 0 || $i64_clz(a) === 0) {
    return undefined;
  }
  if (b === 0n) {
    $panic();
  }
  const quotient = BigInt.asUintN(64, BigInt.asUintN(64, 18446744073709551615n) / BigInt.asUintN(64, b));
  return BigInt.asUintN(64, a) > BigInt.asUintN(64, quotient) ? undefined : BigInt.asUintN(64, a * b);
}
function _M0FPC14json23json__pow10__fast__path(exponent) {
  const _p = exponent & 31;
  return _p >>> 0 < _M0FPC14json12pow10__table.length ? _M0FPC14json12pow10__table[_p] : $oob();
}
function _M0MPC14json14JsonNumberScan17try__fast__double(self) {
  if (BigInt.asUintN(64, self.mantissa) === BigInt.asUintN(64, 0n)) {
    return self.negative ? -0 : 0;
  }
  if (self.many_digits || (BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 18446744073709551594n) || (BigInt.asIntN(64, self.exponent) > BigInt.asIntN(64, 37n) || BigInt.asUintN(64, self.mantissa) > BigInt.asUintN(64, 9007199254740992n)))) {
    return _M0FPC16double14not__a__number;
  }
  let value;
  if (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, 22n)) {
    const value$2 = $f64_convert_i64_u(BigInt.asUintN(64, self.mantissa));
    value = BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 0n) ? value$2 / _M0FPC14json23json__pow10__fast__path(-(Number(BigInt.asIntN(32, self.exponent)) | 0) | 0) : value$2 * _M0FPC14json23json__pow10__fast__path(Number(BigInt.asIntN(32, self.exponent)) | 0);
  } else {
    const shift = BigInt.asUintN(64, self.exponent - 22n);
    const _tmp = self.mantissa;
    const _p = Number(BigInt.asIntN(32, shift)) | 0;
    const _bind = _M0FPC14json12checked__mul(_tmp, _p >>> 0 < _M0FPC14json17int__pow10__table.length ? _M0FPC14json17int__pow10__table[_p] : $oob());
    if (_bind === undefined) {
      return _M0FPC16double14not__a__number;
    } else {
      const _Some = _bind;
      const _mantissa = _Some;
      if (BigInt.asUintN(64, _mantissa) > BigInt.asUintN(64, 9007199254740992n)) {
        return _M0FPC16double14not__a__number;
      }
      value = $f64_convert_i64_u(BigInt.asUintN(64, _mantissa)) * _M0FPC14json23json__pow10__fast__path(22);
    }
  }
  return self.negative ? -value : value;
}
function _M0MPC14json12ParseContext17lex__integer__end(ctx, start, end) {
  const _bind = ctx.input;
  const negative = _bind.str.charCodeAt(_bind.start + start | 0) === 45;
  const number_start = negative ? start + 1 | 0 : start;
  let _tmp = number_start;
  let _tmp$2 = 0n;
  while (true) {
    const i = _tmp;
    const acc = _tmp$2;
    if (i >= end) {
      const value = negative ? BigInt.asUintN(64, -acc) : acc;
      const _bind$2 = $f64_convert_i64(BigInt.asIntN(64, value));
      const _bind$3 = undefined;
      return new _M0TPC14json11LexedNumber(_bind$3, _bind$2);
    }
    const _bind$2 = ctx.input;
    const digit = BigInt.asUintN(64, BigInt(_bind$2.str.charCodeAt(_bind$2.start + i | 0) - 48 | 0));
    if (10n === 0n) {
      $panic();
    }
    if (BigInt.asIntN(64, acc) > BigInt.asIntN(64, BigInt.asUintN(64, BigInt.asIntN(64, BigInt.asUintN(64, 9007199254740991n - digit)) / BigInt.asIntN(64, 10n)))) {
      const s = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
      let _try_err;
      _L: {
        const _bind$3 = _M0FPC28internal7strconv13parse__double(s);
        let value;
        if (_bind$3.$tag === 1) {
          const _ok = _bind$3;
          value = _ok._0;
        } else {
          const _err = _bind$3;
          _try_err = _err._0;
          break _L;
        }
        const _bind$4 = s;
        return new _M0TPC14json11LexedNumber(_bind$4, value);
      }
      let _tmp$3;
      if (negative) {
        const _bind$3 = s;
        _tmp$3 = new _M0TPC14json11LexedNumber(_bind$3, _M0FPC16double13neg__infinity);
      } else {
        const _bind$3 = s;
        _tmp$3 = new _M0TPC14json11LexedNumber(_bind$3, _M0FPC16double8infinity);
      }
      return _tmp$3;
    }
    _tmp = i + 1 | 0;
    _tmp$2 = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + digit);
    continue;
  }
}
function _M0MPC14json12ParseContext18scan__json__number(ctx, start, end) {
  const _bind = ctx.input;
  const negative = _bind.str.charCodeAt(_bind.start + start | 0) === 45;
  let has_decimal = false;
  let has_exponent = false;
  let exponent_negative = false;
  let exponent_part = 0n;
  let fractional_digits = 0;
  let mantissa = 0n;
  let significant_digits = 0;
  let seen_nonzero = false;
  const _bind$2 = negative ? start + 1 | 0 : start;
  let _tmp = _bind$2;
  while (true) {
    const i = _tmp;
    if (i < end) {
      _L: {
        _L$2: {
          const _bind$3 = ctx.input;
          const _bind$4 = _bind$3.str.charCodeAt(_bind$3.start + i | 0);
          if (_bind$4 >= 48 && _bind$4 <= 57) {
            const digit = _bind$4 - 48 | 0;
            if (has_exponent) {
              if (BigInt.asIntN(64, exponent_part) < BigInt.asIntN(64, 100000n)) {
                const next_exponent = BigInt.asUintN(64, BigInt.asUintN(64, exponent_part * 10n) + BigInt.asUintN(64, BigInt(digit)));
                exponent_part = BigInt.asIntN(64, next_exponent) > BigInt.asIntN(64, 100000n) ? 100000n : next_exponent;
              }
            } else {
              if (has_decimal) {
                fractional_digits = fractional_digits + 1 | 0;
              }
              if (digit !== 0 || seen_nonzero) {
                seen_nonzero = true;
                significant_digits = significant_digits + 1 | 0;
                if (significant_digits <= 19) {
                  mantissa = BigInt.asUintN(64, BigInt.asUintN(64, mantissa * 10n) + BigInt.asUintN(64, BigInt(digit >>> 0)));
                }
              }
            }
          } else {
            if (_bind$4 === 46) {
              has_decimal = true;
            } else {
              if (_bind$4 === 101) {
                break _L$2;
              } else {
                if (_bind$4 === 69) {
                  break _L$2;
                }
              }
            }
          }
          break _L;
        }
        has_exponent = true;
        if ((i + 1 | 0) < end) {
          const _bind$3 = ctx.input;
          const next = _bind$3.str.charCodeAt(_bind$3.start + (i + 1 | 0) | 0);
          if (next === 45) {
            exponent_negative = true;
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const exponent_part$2 = exponent_negative ? BigInt.asUintN(64, -exponent_part) : exponent_part;
  return new _M0TPC14json14JsonNumberScan(negative, !has_decimal && !has_exponent, mantissa, BigInt.asUintN(64, exponent_part$2 - BigInt.asUintN(64, BigInt(fractional_digits))), significant_digits > 19);
}
function _M0MPC14json12ParseContext18lex__number__value(ctx, start, end) {
  const scan = _M0MPC14json12ParseContext18scan__json__number(ctx, start, end);
  if (scan.is_integer) {
    if (!scan.many_digits && (BigInt.asUintN(64, scan.exponent) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, scan.mantissa) <= BigInt.asUintN(64, 9007199254740991n))) {
      const v = $f64_convert_i64(BigInt.asIntN(64, scan.mantissa));
      const value = scan.negative ? -v : v;
      const _bind = undefined;
      return new _M0TPC14json11LexedNumber(_bind, value);
    }
    return _M0MPC14json12ParseContext17lex__integer__end(ctx, start, end);
  }
  const fast = _M0MPC14json14JsonNumberScan17try__fast__double(scan);
  if (!(fast !== fast)) {
    const _bind = undefined;
    return new _M0TPC14json11LexedNumber(_bind, fast);
  }
  if (!scan.many_digits) {
    const fast$2 = _M0FPC28internal7strconv20try__eisel__lemire64(scan.mantissa, scan.exponent, scan.negative);
    if (!(fast$2 !== fast$2)) {
      const _bind = undefined;
      return new _M0TPC14json11LexedNumber(_bind, fast$2);
    }
  }
  const s = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
  let _try_err;
  _L: {
    const _bind = _M0FPC28internal7strconv13parse__double(s);
    let d;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      d = _ok._0;
    } else {
      const _err = _bind;
      _try_err = _err._0;
      break _L;
    }
    const _bind$2 = undefined;
    return new _M0TPC14json11LexedNumber(_bind$2, d);
  }
  if (scan.negative) {
    const _bind = s;
    return new _M0TPC14json11LexedNumber(_bind, _M0FPC16double13neg__infinity);
  } else {
    const _bind = s;
    return new _M0TPC14json11LexedNumber(_bind, _M0FPC16double8infinity);
  }
}
function _M0MPC14json12ParseContext16lex__number__end(ctx, start, end) {
  const number = _M0MPC14json12ParseContext18lex__number__value(ctx, start, end);
  if (ctx.preserve_number_repr) {
    const _bind = number.value;
    const _bind$2 = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
    return new _M0TPC14json11LexedNumber(_bind$2, _bind);
  } else {
    return number;
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGiE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGiE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGuE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext12reject__charGcE(ctx, blame$46$opt) {
  let blame;
  if (blame$46$opt === undefined) {
    blame = ctx.offset;
  } else {
    const _Some = blame$46$opt;
    blame = _Some;
  }
  return _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, blame);
}
function _M0MPC14json12ParseContext12reject__charGiE(ctx, blame$46$opt) {
  let blame;
  if (blame$46$opt === undefined) {
    blame = ctx.offset;
  } else {
    const _Some = blame$46$opt;
    blame = _Some;
  }
  return _M0MPC14json12ParseContext20reject__char_2einnerGiE(ctx, blame);
}
function _M0MPC14json12ParseContext16lex__hex__digits(ctx, n) {
  let _tmp;
  let _tmp$2 = 0;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp$2;
    const r = _tmp$3;
    if (_ < n) {
      if (ctx.offset < ctx.end_offset) {
        const _bind = ctx.input;
        const unit = _bind.str.charCodeAt(_bind.start + ctx.offset | 0);
        let d;
        if (unit >= 48 && unit <= 57) {
          d = unit - 48 | 0;
        } else {
          if (unit >= 65 && unit <= 70) {
            d = (unit - 65 | 0) + 10 | 0;
          } else {
            if (unit >= 97 && unit <= 102) {
              d = (unit - 97 | 0) + 10 | 0;
            } else {
              const _bind$2 = _M0MPC14json12ParseContext12reject__charGiE(ctx, undefined);
              if (_bind$2.$tag === 1) {
                const _ok = _bind$2;
                d = _ok._0;
              } else {
                return _bind$2;
              }
            }
          }
        }
        ctx.offset = ctx.offset + 1 | 0;
        _tmp$2 = _ + 1 | 0;
        _tmp$3 = r << 4 | d;
        continue;
      } else {
        return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
      }
    } else {
      _tmp = r;
      break;
    }
  }
  return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start) {
  return _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, escape_start - ctx.offset | 0);
}
function _M0MPC14json12ParseContext20lex__unicode__escape(ctx) {
  const escape_start = ctx.offset - 2 | 0;
  const _bind = _M0MPC14json12ParseContext16lex__hex__digits(ctx, 4);
  let first;
  if (_bind.$tag === 1) {
    const _ok = _bind;
    first = _ok._0;
  } else {
    return _bind;
  }
  if (first >= 55296 && first <= 56319) {
    _L: {
      const _bind$2 = _M0MPC16string10StringView3get(ctx.input, ctx.offset);
      if (_bind$2 === -1) {
        break _L;
      } else {
        const _Some = _bind$2;
        const _x = _Some;
        if (_x === 92) {
          const _scanner_data_461 = ctx.input;
          const _scanner_data_start_462 = _scanner_data_461.start;
          const _scan_cursor_467 = ctx.offset;
          if (_scan_cursor_467 >>> 0 > (_scanner_data_461.end - _scanner_data_461.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_458 = _scanner_data_start_462 + _scan_cursor_467 | 0;
          const _input_end_460 = _scanner_data_start_462 + (_scanner_data_461.end - _scanner_data_461.start | 0) | 0;
          const _start_459 = _cursor_458;
          let _accept_state_463 = -1;
          let _match_end_464 = -1;
          let _labelled_block_result;
          _L$2: {
            if (_cursor_458 < _input_end_460) {
              const _next_char_466 = _scanner_data_461.str.charCodeAt(_cursor_458);
              _cursor_458 = _cursor_458 + 1 | 0;
              if (_next_char_466 < 93) {
                if (_next_char_466 < 92) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  if (_cursor_458 < _input_end_460) {
                    if (_scanner_data_461.str.charCodeAt(_cursor_458) === 117) {
                      _cursor_458 = _cursor_458 + 1 | 0;
                      _accept_state_463 = 1;
                      _match_end_464 = _cursor_458;
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                }
              } else {
                if (_next_char_466 > 56319) {
                  if (_next_char_466 < 57344) {
                    _accept_state_463 = 0;
                    _match_end_464 = _cursor_458;
                    _labelled_block_result = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
          const _bind$3 = _accept_state_463;
          switch (_bind$3) {
            case 1: {
              const _p = _match_end_464 - _scanner_data_start_462 | 0;
              ctx.offset = _p;
              break;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$2 = _start_459 - _scanner_data_start_462 | 0;
              ctx.offset = _p$2;
              ctx.offset = ctx.offset + 1 | 0;
              const _bind$4 = _M0MPC14json12ParseContext20reject__char_2einnerGuE(ctx, escape_start);
              if (_bind$4.$tag === 1) {
                const _ok = _bind$4;
                _ok._0;
              } else {
                return _bind$4;
              }
            }
          }
          const _bind$5 = _M0MPC14json12ParseContext16lex__hex__digits(ctx, 4);
          let second;
          if (_bind$5.$tag === 1) {
            const _ok = _bind$5;
            second = _ok._0;
          } else {
            return _bind$5;
          }
          return second >= 56320 && second <= 57343 ? new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(((first << 10) + second | 0) - 56613888 | 0) : _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start);
        } else {
          break _L;
        }
      }
    }
    return _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, escape_start);
  } else {
    return first >= 56320 && first <= 57343 ? _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start) : new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(first);
  }
}
function _M0MPC14json12ParseContext11lex__escape(ctx) {
  const i = ctx.offset;
  if (i < ctx.end_offset) {
    const _bind = ctx.input;
    const escape = _bind.str.charCodeAt(_bind.start + i | 0);
    ctx.offset = i + 1 | 0;
    _L: {
      switch (escape) {
        case 98: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(8);
        }
        case 102: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(12);
        }
        case 110: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(10);
        }
        case 114: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(13);
        }
        case 116: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(9);
        }
        case 34: {
          break _L;
        }
        case 92: {
          break _L;
        }
        case 47: {
          break _L;
        }
        case 117: {
          return _M0MPC14json12ParseContext20lex__unicode__escape(ctx);
        }
        default: {
          ctx.offset = i;
          return _M0MPC14json12ParseContext12reject__charGcE(ctx, undefined);
        }
      }
    }
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(escape);
  } else {
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext17lex__string__slow(ctx, run_start) {
  const end = ctx.end_offset;
  const _p = end - run_start | 0;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(_p < 32 ? _p : 32);
  const _p$2 = ctx.input;
  const base = _p$2.start;
  const _p$3 = ctx.input;
  const input = _p$3.str;
  let _tmp = ctx.offset;
  let _tmp$2 = run_start;
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp;
    const start = _tmp$2;
    if (i < end) {
      const unit = input.charCodeAt(base + i | 0);
      if (unit <= 92) {
        if (unit < 32) {
          ctx.offset = i + 1 | 0;
          const _bind = _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, -1);
          if (_bind.$tag === 1) {
            const _ok = _bind;
            _ok._0;
          } else {
            return _bind;
          }
        }
        if (unit === 34 || unit === 92) {
          if (start < i) {
            _M0IPB13StringBuilderPB6Logger11write__view(buf, new _M0TPC16string10StringView(input, base + start | 0, base + i | 0));
          }
          if (unit === 34) {
            ctx.offset = i + 1 | 0;
            break;
          }
          ctx.offset = i + 1 | 0;
          const _bind = _M0MPC14json12ParseContext11lex__escape(ctx);
          let _tmp$4;
          if (_bind.$tag === 1) {
            const _ok = _bind;
            _tmp$4 = _ok._0;
          } else {
            return _bind;
          }
          _M0IPB13StringBuilderPB6Logger11write__char(buf, _tmp$4);
          _tmp = ctx.offset;
          _tmp$2 = ctx.offset;
          _tmp$3 = ctx.offset + 32 | 0;
          continue;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
    }
  }
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(buf.val);
}
function _M0MPC14json12ParseContext11lex__string(ctx) {
  const string_start = ctx.offset;
  const end = ctx.end_offset;
  let _tmp = string_start;
  while (true) {
    const i = _tmp;
    if (i < end) {
      const _bind = ctx.input;
      const c = _bind.str.charCodeAt(_bind.start + i | 0);
      if (c === 34) {
        ctx.offset = i + 1 | 0;
        const _p = ctx.input;
        const base = _p.start;
        const _p$2 = ctx.input;
        return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(_p$2.str.substring(base + string_start | 0, base + i | 0));
      } else {
        if (c === 92) {
          ctx.offset = i;
          const _bind$2 = _M0MPC14json12ParseContext17lex__string__slow(ctx, string_start);
          let _tmp$2;
          if (_bind$2.$tag === 1) {
            const _ok = _bind$2;
            _tmp$2 = _ok._0;
          } else {
            return _bind$2;
          }
          return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(_tmp$2);
        } else {
          if (c < 32) {
            ctx.offset = i + 1 | 0;
            const _bind$2 = _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, -1);
            if (_bind$2.$tag === 1) {
              const _ok = _bind$2;
              _ok._0;
            } else {
              return _bind$2;
            }
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
}
function _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGORPC14json4JsonE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext16unexpected__charGsE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext16unexpected__charGuE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext17unexpected__tokenGORPC14json4JsonE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
}
function _M0MPC14json12ParseContext17unexpected__tokenGsE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGsE(ctx);
}
function _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGuE(ctx);
}
function _M0MPC14json12ParseContext10lex__value(ctx) {
  const _scanner_data_280 = ctx.input;
  const _scanner_data_start_281 = _scanner_data_280.start;
  const _scan_cursor_315 = ctx.offset;
  if (_scan_cursor_315 >>> 0 > (_scanner_data_280.end - _scanner_data_280.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_277 = _scanner_data_start_281 + _scan_cursor_315 | 0;
  const _input_end_279 = _scanner_data_start_281 + (_scanner_data_280.end - _scanner_data_280.start | 0) | 0;
  const _start_278 = _cursor_277;
  let _accept_state_282 = -1;
  let _match_end_283 = -1;
  let _match_tag_saver_0_284 = -1;
  let _tag_0_297 = -1;
  let _labelled_block_result;
  _L: {
    let _labelled_block_result$2;
    _L$2: {
      let _labelled_block_result$3;
      _L$3: {
        let _labelled_block_result$4;
        _L$4: {
          let _labelled_block_result$5;
          _L$5: {
            let _labelled_block_result$6;
            _L$6: {
              let _labelled_block_result$7;
              _L$7: {
                let _labelled_block_result$8;
                _L$8: {
                  let _labelled_block_result$9;
                  _L$9: {
                    let _labelled_block_result$10;
                    _L$10: {
                      let _labelled_block_result$11;
                      _L$11: {
                        let _labelled_block_result$12;
                        _L$12: {
                          _tag_0_297 = _cursor_277;
                          if (_cursor_277 < _input_end_279) {
                            let _labelled_block_result$13;
                            _L$13: {
                              const _next_char_301 = _scanner_data_280.str.charCodeAt(_cursor_277);
                              _cursor_277 = _cursor_277 + 1 | 0;
                              if (_next_char_301 < 58) {
                                if (_next_char_301 < 33) {
                                  if (_next_char_301 < 13) {
                                    if (_next_char_301 >= 9 && _next_char_301 <= 10) {
                                      _labelled_block_result$13 = undefined;
                                      break _L$13;
                                    } else {
                                      _labelled_block_result = undefined;
                                      break _L;
                                    }
                                  } else {
                                    if (_next_char_301 > 13) {
                                      if (_next_char_301 < 32) {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      } else {
                                        _labelled_block_result$13 = undefined;
                                        break _L$13;
                                      }
                                    } else {
                                      _labelled_block_result$13 = undefined;
                                      break _L$13;
                                    }
                                  }
                                } else {
                                  if (_next_char_301 > 33) {
                                    if (_next_char_301 < 46) {
                                      if (_next_char_301 < 35) {
                                        _labelled_block_result$10 = undefined;
                                        break _L$10;
                                      } else {
                                        if (_next_char_301 > 44) {
                                          _labelled_block_result$12 = undefined;
                                          break _L$12;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      if (_next_char_301 > 47) {
                                        if (_next_char_301 < 49) {
                                          _labelled_block_result$9 = undefined;
                                          break _L$9;
                                        } else {
                                          _labelled_block_result$11 = undefined;
                                          break _L$11;
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    _labelled_block_result = undefined;
                                    break _L;
                                  }
                                }
                              } else {
                                if (_next_char_301 > 90) {
                                  if (_next_char_301 < 116) {
                                    if (_next_char_301 < 103) {
                                      if (_next_char_301 < 92) {
                                        _labelled_block_result$3 = undefined;
                                        break _L$3;
                                      } else {
                                        if (_next_char_301 > 101) {
                                          _labelled_block_result$2 = undefined;
                                          break _L$2;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      if (_next_char_301 > 109) {
                                        if (_next_char_301 < 111) {
                                          _labelled_block_result$4 = undefined;
                                          break _L$4;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    if (_next_char_301 > 116) {
                                      if (_next_char_301 < 124) {
                                        if (_next_char_301 < 123) {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        } else {
                                          _labelled_block_result$3 = undefined;
                                          break _L$3;
                                        }
                                      } else {
                                        if (_next_char_301 > 56319) {
                                          if (_next_char_301 < 57344) {
                                            _accept_state_282 = 0;
                                            _match_end_283 = _cursor_277;
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      _labelled_block_result$7 = undefined;
                                      break _L$7;
                                    }
                                  }
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L;
                                }
                              }
                            }
                            while (true) {
                              _tag_0_297 = _cursor_277;
                              if (_cursor_277 < _input_end_279) {
                                let _labelled_block_result$14;
                                _L$14: {
                                  const _next_char_299 = _scanner_data_280.str.charCodeAt(_cursor_277);
                                  _cursor_277 = _cursor_277 + 1 | 0;
                                  if (_next_char_299 < 49) {
                                    if (_next_char_299 < 33) {
                                      if (_next_char_299 < 13) {
                                        if (_next_char_299 >= 9 && _next_char_299 <= 10) {
                                          _labelled_block_result$14 = undefined;
                                          break _L$14;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      } else {
                                        if (_next_char_299 > 13) {
                                          if (_next_char_299 < 32) {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result$14 = undefined;
                                            break _L$14;
                                          }
                                        } else {
                                          _labelled_block_result$14 = undefined;
                                          break _L$14;
                                        }
                                      }
                                    } else {
                                      if (_next_char_299 > 33) {
                                        if (_next_char_299 < 45) {
                                          if (_next_char_299 < 35) {
                                            _labelled_block_result$10 = undefined;
                                            break _L$10;
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        } else {
                                          if (_next_char_299 > 45) {
                                            if (_next_char_299 < 48) {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            } else {
                                              _labelled_block_result$9 = undefined;
                                              break _L$9;
                                            }
                                          } else {
                                            _labelled_block_result$12 = undefined;
                                            break _L$12;
                                          }
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    if (_next_char_299 > 57) {
                                      if (_next_char_299 < 110) {
                                        if (_next_char_299 < 92) {
                                          if (_next_char_299 < 91) {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result$3 = undefined;
                                            break _L$3;
                                          }
                                        } else {
                                          if (_next_char_299 > 101) {
                                            if (_next_char_299 < 103) {
                                              _labelled_block_result$2 = undefined;
                                              break _L$2;
                                            } else {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            }
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        }
                                      } else {
                                        if (_next_char_299 > 110) {
                                          if (_next_char_299 < 117) {
                                            if (_next_char_299 < 116) {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            } else {
                                              _labelled_block_result$7 = undefined;
                                              break _L$7;
                                            }
                                          } else {
                                            if (_next_char_299 > 122) {
                                              if (_next_char_299 < 124) {
                                                _labelled_block_result$3 = undefined;
                                                break _L$3;
                                              } else {
                                                _labelled_block_result = undefined;
                                                break _L;
                                              }
                                            } else {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            }
                                          }
                                        } else {
                                          _labelled_block_result$4 = undefined;
                                          break _L$4;
                                        }
                                      }
                                    } else {
                                      _labelled_block_result$11 = undefined;
                                      break _L$11;
                                    }
                                  }
                                }
                                continue;
                              } else {
                                _labelled_block_result = undefined;
                                break _L;
                              }
                            }
                          } else {
                            _labelled_block_result = undefined;
                            break _L;
                          }
                        }
                        _accept_state_282 = 1;
                        _match_end_283 = _cursor_277;
                        if (_cursor_277 < _input_end_279) {
                          const _next_char_303 = _scanner_data_280.str.charCodeAt(_cursor_277);
                          _cursor_277 = _cursor_277 + 1 | 0;
                          if (_next_char_303 < 49) {
                            if (_next_char_303 < 48) {
                              _labelled_block_result = undefined;
                              break _L;
                            } else {
                              _labelled_block_result$9 = undefined;
                              break _L$9;
                            }
                          } else {
                            if (_next_char_303 > 57) {
                              _labelled_block_result = undefined;
                              break _L;
                            } else {
                              _labelled_block_result$11 = undefined;
                              break _L$11;
                            }
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      }
                      while (true) {
                        _match_tag_saver_0_284 = _tag_0_297;
                        _accept_state_282 = 2;
                        _match_end_283 = _cursor_277;
                        if (_cursor_277 < _input_end_279) {
                          const _next_char_305 = _scanner_data_280.str.charCodeAt(_cursor_277);
                          _cursor_277 = _cursor_277 + 1 | 0;
                          if (_next_char_305 < 58) {
                            if (_next_char_305 < 47) {
                              if (_next_char_305 < 46) {
                                _labelled_block_result = undefined;
                                break _L;
                              } else {
                                _labelled_block_result$8 = undefined;
                                break _L$8;
                              }
                            } else {
                              if (_next_char_305 > 47) {
                                continue;
                              } else {
                                _labelled_block_result = undefined;
                                break _L;
                              }
                            }
                          } else {
                            if (_next_char_305 > 68) {
                              if (_next_char_305 < 101) {
                                if (_next_char_305 < 70) {
                                  _labelled_block_result$6 = undefined;
                                  break _L$6;
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L;
                                }
                              } else {
                                if (_next_char_305 > 101) {
                                  _labelled_block_result = undefined;
                                  break _L;
                                } else {
                                  _labelled_block_result$6 = undefined;
                                  break _L$6;
                                }
                              }
                            } else {
                              _labelled_block_result = undefined;
                              break _L;
                            }
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      }
                    }
                    _accept_state_282 = 3;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  }
                  _match_tag_saver_0_284 = _tag_0_297;
                  _accept_state_282 = 2;
                  _match_end_283 = _cursor_277;
                  if (_cursor_277 < _input_end_279) {
                    const _next_char_306 = _scanner_data_280.str.charCodeAt(_cursor_277);
                    _cursor_277 = _cursor_277 + 1 | 0;
                    if (_next_char_306 < 69) {
                      if (_next_char_306 === 46) {
                        _labelled_block_result$8 = undefined;
                        break _L$8;
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    } else {
                      if (_next_char_306 > 69) {
                        if (_next_char_306 === 101) {
                          _labelled_block_result$6 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      } else {
                        _labelled_block_result$6 = undefined;
                        break _L$6;
                      }
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                }
                _accept_state_282 = 4;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  const _next_char_309 = _scanner_data_280.str.charCodeAt(_cursor_277);
                  _cursor_277 = _cursor_277 + 1 | 0;
                  if (_next_char_309 >= 48 && _next_char_309 <= 57) {
                    while (true) {
                      _match_tag_saver_0_284 = _tag_0_297;
                      _accept_state_282 = 2;
                      _match_end_283 = _cursor_277;
                      if (_cursor_277 < _input_end_279) {
                        const _next_char_308 = _scanner_data_280.str.charCodeAt(_cursor_277);
                        _cursor_277 = _cursor_277 + 1 | 0;
                        if (_next_char_308 < 69) {
                          if (_next_char_308 >= 48 && _next_char_308 <= 57) {
                            continue;
                          } else {
                            _labelled_block_result = undefined;
                            break _L;
                          }
                        } else {
                          if (_next_char_308 > 69) {
                            if (_next_char_308 === 101) {
                              _labelled_block_result$6 = undefined;
                              break _L$6;
                            } else {
                              _labelled_block_result = undefined;
                              break _L;
                            }
                          } else {
                            _labelled_block_result$6 = undefined;
                            break _L$6;
                          }
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
              _accept_state_282 = 5;
              _match_end_283 = _cursor_277;
              if (_cursor_277 < _input_end_279) {
                if (_scanner_data_280.str.charCodeAt(_cursor_277) === 114) {
                  _cursor_277 = _cursor_277 + 1 | 0;
                  _accept_state_282 = 5;
                  _match_end_283 = _cursor_277;
                  if (_cursor_277 < _input_end_279) {
                    if (_scanner_data_280.str.charCodeAt(_cursor_277) === 117) {
                      _cursor_277 = _cursor_277 + 1 | 0;
                      _accept_state_282 = 5;
                      _match_end_283 = _cursor_277;
                      if (_cursor_277 < _input_end_279) {
                        if (_scanner_data_280.str.charCodeAt(_cursor_277) === 101) {
                          _cursor_277 = _cursor_277 + 1 | 0;
                          _accept_state_282 = 6;
                          _match_end_283 = _cursor_277;
                          _labelled_block_result = undefined;
                          break _L;
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            }
            _accept_state_282 = 7;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              let _labelled_block_result$7;
              _L$7: {
                const _next_char_311 = _scanner_data_280.str.charCodeAt(_cursor_277);
                _cursor_277 = _cursor_277 + 1 | 0;
                if (_next_char_311 < 45) {
                  if (_next_char_311 === 43) {
                    _labelled_block_result$7 = undefined;
                    break _L$7;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  if (_next_char_311 > 45) {
                    if (_next_char_311 >= 48 && _next_char_311 <= 57) {
                      _labelled_block_result$5 = undefined;
                      break _L$5;
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    _labelled_block_result$7 = undefined;
                    break _L$7;
                  }
                }
              }
              _accept_state_282 = 7;
              _match_end_283 = _cursor_277;
              if (_cursor_277 < _input_end_279) {
                const _next_char_310 = _scanner_data_280.str.charCodeAt(_cursor_277);
                _cursor_277 = _cursor_277 + 1 | 0;
                if (_next_char_310 >= 48 && _next_char_310 <= 57) {
                  _labelled_block_result$5 = undefined;
                  break _L$5;
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          }
          while (true) {
            _match_tag_saver_0_284 = _tag_0_297;
            _accept_state_282 = 2;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              const _next_char_314 = _scanner_data_280.str.charCodeAt(_cursor_277);
              _cursor_277 = _cursor_277 + 1 | 0;
              if (_next_char_314 >= 48 && _next_char_314 <= 57) {
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          }
        }
        _accept_state_282 = 5;
        _match_end_283 = _cursor_277;
        if (_cursor_277 < _input_end_279) {
          if (_scanner_data_280.str.charCodeAt(_cursor_277) === 117) {
            _cursor_277 = _cursor_277 + 1 | 0;
            _accept_state_282 = 5;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
                _cursor_277 = _cursor_277 + 1 | 0;
                _accept_state_282 = 5;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
                    _cursor_277 = _cursor_277 + 1 | 0;
                    _accept_state_282 = 8;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        } else {
          _labelled_block_result = undefined;
          break _L;
        }
      }
      _accept_state_282 = 9;
      _match_end_283 = _cursor_277;
      _labelled_block_result = undefined;
      break _L;
    }
    _accept_state_282 = 5;
    _match_end_283 = _cursor_277;
    if (_cursor_277 < _input_end_279) {
      if (_scanner_data_280.str.charCodeAt(_cursor_277) === 97) {
        _cursor_277 = _cursor_277 + 1 | 0;
        _accept_state_282 = 5;
        _match_end_283 = _cursor_277;
        if (_cursor_277 < _input_end_279) {
          if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
            _cursor_277 = _cursor_277 + 1 | 0;
            _accept_state_282 = 5;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              if (_scanner_data_280.str.charCodeAt(_cursor_277) === 115) {
                _cursor_277 = _cursor_277 + 1 | 0;
                _accept_state_282 = 5;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  if (_scanner_data_280.str.charCodeAt(_cursor_277) === 101) {
                    _cursor_277 = _cursor_277 + 1 | 0;
                    _accept_state_282 = 10;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        } else {
          _labelled_block_result = undefined;
          break _L;
        }
      } else {
        _labelled_block_result = undefined;
        break _L;
      }
    } else {
      _labelled_block_result = undefined;
      break _L;
    }
  }
  const _bind = _accept_state_282;
  switch (_bind) {
    case 9: {
      const _p = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(undefined);
    }
    case 3: {
      const _p$2 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$2;
      const _bind$2 = _M0MPC14json12ParseContext11lex__string(ctx);
      let _p$3;
      if (_bind$2.$tag === 1) {
        const _ok = _bind$2;
        _p$3 = _ok._0;
      } else {
        return _bind$2;
      }
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6String(_p$3));
    }
    case 2: {
      const num_start = _match_tag_saver_0_284;
      const num_end = _match_end_283;
      const _p$4 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$4;
      const num_end$2 = ctx.offset;
      const _bind$3 = _M0MPC14json12ParseContext16lex__number__end(ctx, num_end$2 - (num_end - num_start | 0) | 0, num_end$2);
      const _n = _bind$3.value;
      const _repr = _bind$3.repr;
      const repr = _M0MPC16option6Option3mapGRPC16string10StringViewsE(_repr, (repr$2) => _M0MPC16string10StringView9to__owned(repr$2));
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6Number(_n, repr));
    }
    case 8: {
      const _p$5 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$5;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0FPC14json4null);
    }
    case 6: {
      const _p$6 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$6;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0DTPC14json4Json4True__);
    }
    case 10: {
      const _p$7 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$7;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0DTPC14json4Json5False__);
    }
    case 1: {
      const _p$8 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$8;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 4: {
      const _p$9 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$9;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 7: {
      const _p$10 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$10;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 5: {
      const _p$11 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$11;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 0: {
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok($panic("lexscan: cursor is inside a surrogate pair"));
    }
    default: {
      const _p$12 = _start_278 - _scanner_data_start_281 | 0;
      ctx.offset = _p$12;
      return _M0MPC14json12ParseContext17unexpected__tokenGORPC14json4JsonE(ctx);
    }
  }
}
function _M0MPC14json12ParseContext12make_2einner(input, reject_duplicate_keys, preserve_number_repr) {
  return new _M0TPC14json12ParseContext(0, input, input.end - input.start | 0, reject_duplicate_keys, preserve_number_repr);
}
function _M0MPC14json12ParseContext26lex__empty__container__end(ctx, close) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  let _tmp;
  if (ctx.offset < ctx.end_offset) {
    const _bind = ctx.input;
    _tmp = _bind.str.charCodeAt(_bind.start + ctx.offset | 0) === close;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    ctx.offset = ctx.offset + 1 | 0;
    return true;
  } else {
    return false;
  }
}
function _M0MPC14json12ParseContext19lex__property__name(ctx, map) {
  const _scanner_data_640 = ctx.input;
  const _scanner_data_start_641 = _scanner_data_640.start;
  const _scan_cursor_651 = ctx.offset;
  if (_scan_cursor_651 >>> 0 > (_scanner_data_640.end - _scanner_data_640.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_637 = _scanner_data_start_641 + _scan_cursor_651 | 0;
  const _input_end_639 = _scanner_data_start_641 + (_scanner_data_640.end - _scanner_data_640.start | 0) | 0;
  const _start_638 = _cursor_637;
  let _accept_state_642 = -1;
  let _match_end_643 = -1;
  let _labelled_block_result;
  _L: {
    let _labelled_block_result$2;
    _L$2: {
      if (_cursor_637 < _input_end_639) {
        let _labelled_block_result$3;
        _L$3: {
          const _next_char_649 = _scanner_data_640.str.charCodeAt(_cursor_637);
          _cursor_637 = _cursor_637 + 1 | 0;
          if (_next_char_649 < 32) {
            if (_next_char_649 < 11) {
              if (_next_char_649 < 9) {
                _labelled_block_result = undefined;
                break _L;
              } else {
                _labelled_block_result$3 = undefined;
                break _L$3;
              }
            } else {
              if (_next_char_649 > 12) {
                if (_next_char_649 < 14) {
                  _labelled_block_result$3 = undefined;
                  break _L$3;
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            }
          } else {
            if (_next_char_649 > 32) {
              if (_next_char_649 < 35) {
                if (_next_char_649 < 34) {
                  _labelled_block_result = undefined;
                  break _L;
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              } else {
                if (_next_char_649 > 56319) {
                  if (_next_char_649 < 57344) {
                    _accept_state_642 = 0;
                    _match_end_643 = _cursor_637;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
            } else {
              _labelled_block_result$3 = undefined;
              break _L$3;
            }
          }
        }
        while (true) {
          if (_cursor_637 < _input_end_639) {
            let _labelled_block_result$4;
            _L$4: {
              const _next_char_647 = _scanner_data_640.str.charCodeAt(_cursor_637);
              _cursor_637 = _cursor_637 + 1 | 0;
              if (_next_char_647 < 14) {
                if (_next_char_647 < 11) {
                  if (_next_char_647 < 9) {
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$4;
                  }
                } else {
                  if (_next_char_647 > 12) {
                    _labelled_block_result$4 = undefined;
                    break _L$4;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                }
              } else {
                if (_next_char_647 > 31) {
                  if (_next_char_647 < 34) {
                    if (_next_char_647 < 33) {
                      _labelled_block_result$4 = undefined;
                      break _L$4;
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    if (_next_char_647 > 34) {
                      _labelled_block_result = undefined;
                      break _L;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
            }
            continue;
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        }
      } else {
        _labelled_block_result = undefined;
        break _L;
      }
    }
    _accept_state_642 = 1;
    _match_end_643 = _cursor_637;
    _labelled_block_result = undefined;
    break _L;
  }
  const _bind = _accept_state_642;
  switch (_bind) {
    case 1: {
      const _p = _match_end_643 - _scanner_data_start_641 | 0;
      ctx.offset = _p;
      break;
    }
    case 0: {
      $panic("lexscan: cursor is inside a surrogate pair");
      break;
    }
    default: {
      const _p$2 = _start_638 - _scanner_data_start_641 | 0;
      ctx.offset = _p$2;
      const _bind$2 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
      if (_bind$2.$tag === 1) {
        const _ok = _bind$2;
        _ok._0;
      } else {
        return _bind$2;
      }
    }
  }
  const offset = ctx.offset - 1 | 0;
  const _bind$3 = _M0MPC14json12ParseContext11lex__string(ctx);
  let name;
  if (_bind$3.$tag === 1) {
    const _ok = _bind$3;
    name = _ok._0;
  } else {
    return _bind$3;
  }
  if (ctx.reject_duplicate_keys && _M0MPB3Map8containsGsRPC14json4JsonE(map, name)) {
    return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey(_M0FPC14json20offset__to__position(ctx.input, offset), name));
  }
  const _scanner_data_674 = ctx.input;
  const _scanner_data_start_675 = _scanner_data_674.start;
  const _scan_cursor_685 = ctx.offset;
  if (_scan_cursor_685 >>> 0 > (_scanner_data_674.end - _scanner_data_674.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_671 = _scanner_data_start_675 + _scan_cursor_685 | 0;
  const _input_end_673 = _scanner_data_start_675 + (_scanner_data_674.end - _scanner_data_674.start | 0) | 0;
  const _start_672 = _cursor_671;
  let _accept_state_676 = -1;
  let _match_end_677 = -1;
  let _labelled_block_result$2;
  _L$2: {
    let _labelled_block_result$3;
    _L$3: {
      if (_cursor_671 < _input_end_673) {
        let _labelled_block_result$4;
        _L$4: {
          const _next_char_683 = _scanner_data_674.str.charCodeAt(_cursor_671);
          _cursor_671 = _cursor_671 + 1 | 0;
          if (_next_char_683 < 32) {
            if (_next_char_683 < 11) {
              if (_next_char_683 < 9) {
                _labelled_block_result$2 = undefined;
                break _L$2;
              } else {
                _labelled_block_result$4 = undefined;
                break _L$4;
              }
            } else {
              if (_next_char_683 > 12) {
                if (_next_char_683 < 14) {
                  _labelled_block_result$4 = undefined;
                  break _L$4;
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result$2 = undefined;
                break _L$2;
              }
            }
          } else {
            if (_next_char_683 > 32) {
              if (_next_char_683 < 59) {
                if (_next_char_683 < 58) {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$3 = undefined;
                  break _L$3;
                }
              } else {
                if (_next_char_683 > 56319) {
                  if (_next_char_683 < 57344) {
                    _accept_state_676 = 0;
                    _match_end_677 = _cursor_671;
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              }
            } else {
              _labelled_block_result$4 = undefined;
              break _L$4;
            }
          }
        }
        while (true) {
          if (_cursor_671 < _input_end_673) {
            let _labelled_block_result$5;
            _L$5: {
              const _next_char_681 = _scanner_data_674.str.charCodeAt(_cursor_671);
              _cursor_671 = _cursor_671 + 1 | 0;
              if (_next_char_681 < 14) {
                if (_next_char_681 < 11) {
                  if (_next_char_681 < 9) {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$5 = undefined;
                    break _L$5;
                  }
                } else {
                  if (_next_char_681 > 12) {
                    _labelled_block_result$5 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  }
                }
              } else {
                if (_next_char_681 > 31) {
                  if (_next_char_681 < 58) {
                    if (_next_char_681 < 33) {
                      _labelled_block_result$5 = undefined;
                      break _L$5;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    }
                  } else {
                    if (_next_char_681 > 58) {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$3 = undefined;
                      break _L$3;
                    }
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              }
            }
            continue;
          } else {
            _labelled_block_result$2 = undefined;
            break _L$2;
          }
        }
      } else {
        _labelled_block_result$2 = undefined;
        break _L$2;
      }
    }
    _accept_state_676 = 1;
    _match_end_677 = _cursor_671;
    _labelled_block_result$2 = undefined;
    break _L$2;
  }
  const _bind$4 = _accept_state_676;
  switch (_bind$4) {
    case 1: {
      const _p$3 = _match_end_677 - _scanner_data_start_675 | 0;
      ctx.offset = _p$3;
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(name);
    }
    case 0: {
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok($panic("lexscan: cursor is inside a surrogate pair"));
    }
    default: {
      const _p$4 = _start_672 - _scanner_data_start_675 | 0;
      ctx.offset = _p$4;
      return _M0MPC14json12ParseContext17unexpected__tokenGsE(ctx);
    }
  }
}
function _M0MPC14json12ParseContext18stack__safe__parse(ctx, stack) {
  let _tmp;
  let _tmp$2 = stack;
  _L: while (true) {
    const stack$2 = _tmp$2;
    const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$2;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _bind$2 = _ok._0;
    } else {
      return _bind;
    }
    let value;
    if (_bind$2 === undefined) {
      const _bind$3 = ctx.input;
      if (_bind$3.str.charCodeAt(_bind$3.start + (ctx.offset - 1 | 0) | 0) === 123) {
        const _bind$4 = [];
        const map = _M0MPB3Map3MapGsRPC14json4JsonE(new _M0TPB9ArrayViewGUsRPC14json4JsonEE(_bind$4, 0, 0), undefined);
        if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 125)) {
          value = new _M0DTPC14json4Json6Object(map);
        } else {
          const _bind$5 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
          let last_key;
          if (_bind$5.$tag === 1) {
            const _ok = _bind$5;
            last_key = _ok._0;
          } else {
            return _bind$5;
          }
          _tmp$2 = new _M0DTPC14json11ParserStack12InsideObject(map, last_key, stack$2);
          continue;
        }
      } else {
        const vec = new _M0TPB5ArrayGRPC14json4JsonE([], 0);
        if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 93)) {
          value = new _M0DTPC14json4Json5Array(vec);
        } else {
          _tmp$2 = new _M0DTPC14json11ParserStack11InsideArray(vec, stack$2);
          continue;
        }
      }
    } else {
      const _Some = _bind$2;
      value = _Some;
    }
    let _tmp$3 = value;
    let _tmp$4 = stack$2;
    _L$2: while (true) {
      const value$2 = _tmp$3;
      const stack$3 = _tmp$4;
      switch (stack$3.$tag) {
        case 0: {
          _tmp = value$2;
          break _L;
        }
        case 1: {
          const _InsideArray = stack$3;
          const _vec = _InsideArray._0;
          const _next = _InsideArray._1;
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(_vec, value$2);
          const _scanner_data_524 = ctx.input;
          const _scanner_data_start_525 = _scanner_data_524.start;
          const _scan_cursor_536 = ctx.offset;
          if (_scan_cursor_536 >>> 0 > (_scanner_data_524.end - _scanner_data_524.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_521 = _scanner_data_start_525 + _scan_cursor_536 | 0;
          const _input_end_523 = _scanner_data_start_525 + (_scanner_data_524.end - _scanner_data_524.start | 0) | 0;
          const _start_522 = _cursor_521;
          let _accept_state_526 = -1;
          let _match_end_527 = -1;
          let _labelled_block_result;
          _L$3: {
            let _labelled_block_result$2;
            _L$4: {
              let _labelled_block_result$3;
              _L$5: {
                if (_cursor_521 < _input_end_523) {
                  let _labelled_block_result$4;
                  _L$6: {
                    const _next_char_534 = _scanner_data_524.str.charCodeAt(_cursor_521);
                    _cursor_521 = _cursor_521 + 1 | 0;
                    if (_next_char_534 < 33) {
                      if (_next_char_534 < 13) {
                        if (_next_char_534 >= 9 && _next_char_534 <= 10) {
                          _labelled_block_result$4 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_534 > 13) {
                          if (_next_char_534 < 32) {
                            _labelled_block_result = undefined;
                            break _L$3;
                          } else {
                            _labelled_block_result$4 = undefined;
                            break _L$6;
                          }
                        } else {
                          _labelled_block_result$4 = undefined;
                          break _L$6;
                        }
                      }
                    } else {
                      if (_next_char_534 > 43) {
                        if (_next_char_534 < 94) {
                          if (_next_char_534 < 45) {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          } else {
                            if (_next_char_534 > 92) {
                              _labelled_block_result$3 = undefined;
                              break _L$5;
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          }
                        } else {
                          if (_next_char_534 > 56319) {
                            if (_next_char_534 < 57344) {
                              _accept_state_526 = 0;
                              _match_end_527 = _cursor_521;
                              _labelled_block_result = undefined;
                              break _L$3;
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          } else {
                            _labelled_block_result = undefined;
                            break _L$3;
                          }
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$3;
                      }
                    }
                  }
                  while (true) {
                    if (_cursor_521 < _input_end_523) {
                      let _labelled_block_result$5;
                      _L$7: {
                        const _next_char_532 = _scanner_data_524.str.charCodeAt(_cursor_521);
                        _cursor_521 = _cursor_521 + 1 | 0;
                        if (_next_char_532 < 32) {
                          if (_next_char_532 < 11) {
                            if (_next_char_532 < 9) {
                              _labelled_block_result = undefined;
                              break _L$3;
                            } else {
                              _labelled_block_result$5 = undefined;
                              break _L$7;
                            }
                          } else {
                            if (_next_char_532 > 12) {
                              if (_next_char_532 < 14) {
                                _labelled_block_result$5 = undefined;
                                break _L$7;
                              } else {
                                _labelled_block_result = undefined;
                                break _L$3;
                              }
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          }
                        } else {
                          if (_next_char_532 > 32) {
                            if (_next_char_532 < 45) {
                              if (_next_char_532 < 44) {
                                _labelled_block_result = undefined;
                                break _L$3;
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            } else {
                              if (_next_char_532 > 92) {
                                if (_next_char_532 < 94) {
                                  _labelled_block_result$3 = undefined;
                                  break _L$5;
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L$3;
                                }
                              } else {
                                _labelled_block_result = undefined;
                                break _L$3;
                              }
                            }
                          } else {
                            _labelled_block_result$5 = undefined;
                            break _L$7;
                          }
                        }
                      }
                      continue;
                    } else {
                      _labelled_block_result = undefined;
                      break _L$3;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$3;
                }
              }
              _accept_state_526 = 1;
              _match_end_527 = _cursor_521;
              _labelled_block_result = undefined;
              break _L$3;
            }
            _accept_state_526 = 2;
            _match_end_527 = _cursor_521;
            _labelled_block_result = undefined;
            break _L$3;
          }
          const _bind$3 = _accept_state_526;
          switch (_bind$3) {
            case 2: {
              const _p = _match_end_527 - _scanner_data_start_525 | 0;
              ctx.offset = _p;
              _tmp$2 = stack$3;
              continue _L;
            }
            case 1: {
              const _p$2 = _match_end_527 - _scanner_data_start_525 | 0;
              ctx.offset = _p$2;
              _tmp$3 = new _M0DTPC14json4Json5Array(_vec);
              _tmp$4 = _next;
              continue _L$2;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$3 = _start_522 - _scanner_data_start_525 | 0;
              ctx.offset = _p$3;
              const _bind$4 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
              if (_bind$4.$tag === 1) {
                const _ok = _bind$4;
                _ok._0;
              } else {
                return _bind$4;
              }
            }
          }
          break;
        }
        default: {
          const _InsideObject = stack$3;
          const _map = _InsideObject._0;
          const _last_key = _InsideObject._1;
          const _next$2 = _InsideObject._2;
          _M0MPB3Map3setGsRPC14json4JsonE(_map, _last_key, value$2);
          const _scanner_data_562 = ctx.input;
          const _scanner_data_start_563 = _scanner_data_562.start;
          const _scan_cursor_574 = ctx.offset;
          if (_scan_cursor_574 >>> 0 > (_scanner_data_562.end - _scanner_data_562.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_559 = _scanner_data_start_563 + _scan_cursor_574 | 0;
          const _input_end_561 = _scanner_data_start_563 + (_scanner_data_562.end - _scanner_data_562.start | 0) | 0;
          const _start_560 = _cursor_559;
          let _accept_state_564 = -1;
          let _match_end_565 = -1;
          let _labelled_block_result$2;
          _L$4: {
            let _labelled_block_result$3;
            _L$5: {
              let _labelled_block_result$4;
              _L$6: {
                if (_cursor_559 < _input_end_561) {
                  let _labelled_block_result$5;
                  _L$7: {
                    const _next_char_572 = _scanner_data_562.str.charCodeAt(_cursor_559);
                    _cursor_559 = _cursor_559 + 1 | 0;
                    if (_next_char_572 < 33) {
                      if (_next_char_572 < 13) {
                        if (_next_char_572 >= 9 && _next_char_572 <= 10) {
                          _labelled_block_result$5 = undefined;
                          break _L$7;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$4;
                        }
                      } else {
                        if (_next_char_572 > 13) {
                          if (_next_char_572 < 32) {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result$5 = undefined;
                            break _L$7;
                          }
                        } else {
                          _labelled_block_result$5 = undefined;
                          break _L$7;
                        }
                      }
                    } else {
                      if (_next_char_572 > 43) {
                        if (_next_char_572 < 126) {
                          if (_next_char_572 < 45) {
                            _labelled_block_result$3 = undefined;
                            break _L$5;
                          } else {
                            if (_next_char_572 > 124) {
                              _labelled_block_result$4 = undefined;
                              break _L$6;
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          }
                        } else {
                          if (_next_char_572 > 56319) {
                            if (_next_char_572 < 57344) {
                              _accept_state_564 = 0;
                              _match_end_565 = _cursor_559;
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          } else {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          }
                        }
                      } else {
                        _labelled_block_result$2 = undefined;
                        break _L$4;
                      }
                    }
                  }
                  while (true) {
                    if (_cursor_559 < _input_end_561) {
                      let _labelled_block_result$6;
                      _L$8: {
                        const _next_char_570 = _scanner_data_562.str.charCodeAt(_cursor_559);
                        _cursor_559 = _cursor_559 + 1 | 0;
                        if (_next_char_570 < 32) {
                          if (_next_char_570 < 11) {
                            if (_next_char_570 < 9) {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            } else {
                              _labelled_block_result$6 = undefined;
                              break _L$8;
                            }
                          } else {
                            if (_next_char_570 > 12) {
                              if (_next_char_570 < 14) {
                                _labelled_block_result$6 = undefined;
                                break _L$8;
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          }
                        } else {
                          if (_next_char_570 > 32) {
                            if (_next_char_570 < 45) {
                              if (_next_char_570 < 44) {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              } else {
                                _labelled_block_result$3 = undefined;
                                break _L$5;
                              }
                            } else {
                              if (_next_char_570 > 124) {
                                if (_next_char_570 < 126) {
                                  _labelled_block_result$4 = undefined;
                                  break _L$6;
                                } else {
                                  _labelled_block_result$2 = undefined;
                                  break _L$4;
                                }
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            }
                          } else {
                            _labelled_block_result$6 = undefined;
                            break _L$8;
                          }
                        }
                      }
                      continue;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$4;
                    }
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$4;
                }
              }
              _accept_state_564 = 1;
              _match_end_565 = _cursor_559;
              _labelled_block_result$2 = undefined;
              break _L$4;
            }
            _accept_state_564 = 2;
            _match_end_565 = _cursor_559;
            _labelled_block_result$2 = undefined;
            break _L$4;
          }
          const _bind$5 = _accept_state_564;
          switch (_bind$5) {
            case 2: {
              const _p$4 = _match_end_565 - _scanner_data_start_563 | 0;
              ctx.offset = _p$4;
              const _bind$6 = _M0MPC14json12ParseContext19lex__property__name(ctx, _map);
              let _tmp$5;
              if (_bind$6.$tag === 1) {
                const _ok = _bind$6;
                _tmp$5 = _ok._0;
              } else {
                return _bind$6;
              }
              _InsideObject._1 = _tmp$5;
              _tmp$2 = stack$3;
              continue _L;
            }
            case 1: {
              const _p$5 = _match_end_565 - _scanner_data_start_563 | 0;
              ctx.offset = _p$5;
              _tmp$3 = new _M0DTPC14json4Json6Object(_map);
              _tmp$4 = _next$2;
              continue _L$2;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$6 = _start_560 - _scanner_data_start_563 | 0;
              ctx.offset = _p$6;
              const _bind$7 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
              if (_bind$7.$tag === 1) {
                const _ok = _bind$7;
                _ok._0;
              } else {
                return _bind$7;
              }
            }
          }
        }
      }
      continue;
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext16parse__container(ctx, remaining_available_depth) {
  const _bind = ctx.input;
  if (_bind.str.charCodeAt(_bind.start + (ctx.offset - 1 | 0) | 0) === 123) {
    return _M0MPC14json12ParseContext13parse__object(ctx, remaining_available_depth);
  } else {
    return _M0MPC14json12ParseContext12parse__array(ctx, remaining_available_depth);
  }
}
function _M0MPC14json12ParseContext12parse__array(ctx, remaining_available_depth) {
  const vec = new _M0TPB5ArrayGRPC14json4JsonE([], 0);
  if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 93)) {
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json5Array(vec));
  }
  if (remaining_available_depth <= 0) {
    const _bind = _M0MPC14json12ParseContext18stack__safe__parse(ctx, new _M0DTPC14json11ParserStack11InsideArray(vec, _M0DTPC14json11ParserStack9Outermost__));
    let _tmp;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _tmp = _ok._0;
    } else {
      return _bind;
    }
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
  }
  const child_remaining_available_depth = remaining_available_depth - 1 | 0;
  let _tmp;
  _L: while (true) {
    const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$2;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _bind$2 = _ok._0;
    } else {
      return _bind;
    }
    let value;
    if (_bind$2 === undefined) {
      const _bind$3 = _M0MPC14json12ParseContext16parse__container(ctx, child_remaining_available_depth);
      if (_bind$3.$tag === 1) {
        const _ok = _bind$3;
        value = _ok._0;
      } else {
        return _bind$3;
      }
    } else {
      const _Some = _bind$2;
      value = _Some;
    }
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(vec, value);
    const _scanner_data_604 = ctx.input;
    const _scanner_data_start_605 = _scanner_data_604.start;
    const _scan_cursor_616 = ctx.offset;
    if (_scan_cursor_616 >>> 0 > (_scanner_data_604.end - _scanner_data_604.start | 0) >>> 0) {
      $panic("lexscan: cursor is out of range");
    }
    let _cursor_601 = _scanner_data_start_605 + _scan_cursor_616 | 0;
    const _input_end_603 = _scanner_data_start_605 + (_scanner_data_604.end - _scanner_data_604.start | 0) | 0;
    const _start_602 = _cursor_601;
    let _accept_state_606 = -1;
    let _match_end_607 = -1;
    let _labelled_block_result;
    _L$2: {
      let _labelled_block_result$2;
      _L$3: {
        let _labelled_block_result$3;
        _L$4: {
          if (_cursor_601 < _input_end_603) {
            let _labelled_block_result$4;
            _L$5: {
              const _next_char_614 = _scanner_data_604.str.charCodeAt(_cursor_601);
              _cursor_601 = _cursor_601 + 1 | 0;
              if (_next_char_614 < 33) {
                if (_next_char_614 < 13) {
                  if (_next_char_614 >= 9 && _next_char_614 <= 10) {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_614 > 13) {
                    if (_next_char_614 < 32) {
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$4 = undefined;
                      break _L$5;
                    }
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                if (_next_char_614 > 43) {
                  if (_next_char_614 < 94) {
                    if (_next_char_614 < 45) {
                      _labelled_block_result$2 = undefined;
                      break _L$3;
                    } else {
                      if (_next_char_614 > 92) {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_614 > 56319) {
                      if (_next_char_614 < 57344) {
                        _accept_state_606 = 0;
                        _match_end_607 = _cursor_601;
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            while (true) {
              if (_cursor_601 < _input_end_603) {
                let _labelled_block_result$5;
                _L$6: {
                  const _next_char_612 = _scanner_data_604.str.charCodeAt(_cursor_601);
                  _cursor_601 = _cursor_601 + 1 | 0;
                  if (_next_char_612 < 32) {
                    if (_next_char_612 < 11) {
                      if (_next_char_612 < 9) {
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result$5 = undefined;
                        break _L$6;
                      }
                    } else {
                      if (_next_char_612 > 12) {
                        if (_next_char_612 < 14) {
                          _labelled_block_result$5 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_612 > 32) {
                      if (_next_char_612 < 45) {
                        if (_next_char_612 < 44) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_612 > 92) {
                          if (_next_char_612 < 94) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result$5 = undefined;
                      break _L$6;
                    }
                  }
                }
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        _accept_state_606 = 1;
        _match_end_607 = _cursor_601;
        _labelled_block_result = undefined;
        break _L$2;
      }
      _accept_state_606 = 2;
      _match_end_607 = _cursor_601;
      _labelled_block_result = undefined;
      break _L$2;
    }
    const _bind$3 = _accept_state_606;
    switch (_bind$3) {
      case 2: {
        const _p = _match_end_607 - _scanner_data_start_605 | 0;
        ctx.offset = _p;
        continue _L;
      }
      case 1: {
        const _p$2 = _match_end_607 - _scanner_data_start_605 | 0;
        ctx.offset = _p$2;
        _tmp = new _M0DTPC14json4Json5Array(vec);
        break _L;
      }
      case 0: {
        $panic("lexscan: cursor is inside a surrogate pair");
        break;
      }
      default: {
        const _p$3 = _start_602 - _scanner_data_start_605 | 0;
        ctx.offset = _p$3;
        const _bind$4 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
        if (_bind$4.$tag === 1) {
          const _ok = _bind$4;
          _ok._0;
        } else {
          return _bind$4;
        }
      }
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext13parse__object(ctx, remaining_available_depth) {
  const _bind = [];
  const map = _M0MPB3Map3MapGsRPC14json4JsonE(new _M0TPB9ArrayViewGUsRPC14json4JsonEE(_bind, 0, 0), undefined);
  if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 125)) {
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6Object(map));
  }
  if (remaining_available_depth <= 0) {
    const _bind$2 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
    let name;
    if (_bind$2.$tag === 1) {
      const _ok = _bind$2;
      name = _ok._0;
    } else {
      return _bind$2;
    }
    const _bind$3 = _M0MPC14json12ParseContext18stack__safe__parse(ctx, new _M0DTPC14json11ParserStack12InsideObject(map, name, _M0DTPC14json11ParserStack9Outermost__));
    let _tmp;
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      _tmp = _ok._0;
    } else {
      return _bind$3;
    }
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
  }
  const child_remaining_available_depth = remaining_available_depth - 1 | 0;
  let _tmp;
  _L: while (true) {
    const _bind$2 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
    let name;
    if (_bind$2.$tag === 1) {
      const _ok = _bind$2;
      name = _ok._0;
    } else {
      return _bind$2;
    }
    const _bind$3 = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$4;
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      _bind$4 = _ok._0;
    } else {
      return _bind$3;
    }
    let _tmp$2;
    if (_bind$4 === undefined) {
      const _bind$5 = _M0MPC14json12ParseContext16parse__container(ctx, child_remaining_available_depth);
      if (_bind$5.$tag === 1) {
        const _ok = _bind$5;
        _tmp$2 = _ok._0;
      } else {
        return _bind$5;
      }
    } else {
      const _Some = _bind$4;
      _tmp$2 = _Some;
    }
    _M0MPB3Map3setGsRPC14json4JsonE(map, name, _tmp$2);
    const _scanner_data_713 = ctx.input;
    const _scanner_data_start_714 = _scanner_data_713.start;
    const _scan_cursor_725 = ctx.offset;
    if (_scan_cursor_725 >>> 0 > (_scanner_data_713.end - _scanner_data_713.start | 0) >>> 0) {
      $panic("lexscan: cursor is out of range");
    }
    let _cursor_710 = _scanner_data_start_714 + _scan_cursor_725 | 0;
    const _input_end_712 = _scanner_data_start_714 + (_scanner_data_713.end - _scanner_data_713.start | 0) | 0;
    const _start_711 = _cursor_710;
    let _accept_state_715 = -1;
    let _match_end_716 = -1;
    let _labelled_block_result;
    _L$2: {
      let _labelled_block_result$2;
      _L$3: {
        let _labelled_block_result$3;
        _L$4: {
          if (_cursor_710 < _input_end_712) {
            let _labelled_block_result$4;
            _L$5: {
              const _next_char_723 = _scanner_data_713.str.charCodeAt(_cursor_710);
              _cursor_710 = _cursor_710 + 1 | 0;
              if (_next_char_723 < 33) {
                if (_next_char_723 < 13) {
                  if (_next_char_723 >= 9 && _next_char_723 <= 10) {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_723 > 13) {
                    if (_next_char_723 < 32) {
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$4 = undefined;
                      break _L$5;
                    }
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                if (_next_char_723 > 43) {
                  if (_next_char_723 < 126) {
                    if (_next_char_723 < 45) {
                      _labelled_block_result$2 = undefined;
                      break _L$3;
                    } else {
                      if (_next_char_723 > 124) {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_723 > 56319) {
                      if (_next_char_723 < 57344) {
                        _accept_state_715 = 0;
                        _match_end_716 = _cursor_710;
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            while (true) {
              if (_cursor_710 < _input_end_712) {
                let _labelled_block_result$5;
                _L$6: {
                  const _next_char_721 = _scanner_data_713.str.charCodeAt(_cursor_710);
                  _cursor_710 = _cursor_710 + 1 | 0;
                  if (_next_char_721 < 32) {
                    if (_next_char_721 < 11) {
                      if (_next_char_721 < 9) {
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result$5 = undefined;
                        break _L$6;
                      }
                    } else {
                      if (_next_char_721 > 12) {
                        if (_next_char_721 < 14) {
                          _labelled_block_result$5 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_721 > 32) {
                      if (_next_char_721 < 45) {
                        if (_next_char_721 < 44) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_721 > 124) {
                          if (_next_char_721 < 126) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result$5 = undefined;
                      break _L$6;
                    }
                  }
                }
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        _accept_state_715 = 1;
        _match_end_716 = _cursor_710;
        _labelled_block_result = undefined;
        break _L$2;
      }
      _accept_state_715 = 2;
      _match_end_716 = _cursor_710;
      _labelled_block_result = undefined;
      break _L$2;
    }
    const _bind$5 = _accept_state_715;
    switch (_bind$5) {
      case 2: {
        const _p = _match_end_716 - _scanner_data_start_714 | 0;
        ctx.offset = _p;
        continue _L;
      }
      case 1: {
        const _p$2 = _match_end_716 - _scanner_data_start_714 | 0;
        ctx.offset = _p$2;
        _tmp = new _M0DTPC14json4Json6Object(map);
        break _L;
      }
      case 0: {
        $panic("lexscan: cursor is inside a surrogate pair");
        break;
      }
      default: {
        const _p$3 = _start_711 - _scanner_data_start_714 | 0;
        ctx.offset = _p$3;
        const _bind$6 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
        if (_bind$6.$tag === 1) {
          const _ok = _bind$6;
          _ok._0;
        } else {
          return _bind$6;
        }
      }
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0FPC14json13parse_2einner(input, max_nesting_depth, reject_duplicate_keys, preserve_number_repr) {
  const ctx = _M0MPC14json12ParseContext12make_2einner(input, reject_duplicate_keys, preserve_number_repr);
  const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
  let _bind$2;
  if (_bind.$tag === 1) {
    const _ok = _bind;
    _bind$2 = _ok._0;
  } else {
    return _bind;
  }
  let val;
  if (_bind$2 === undefined) {
    const _bind$3 = _M0MPC14json12ParseContext16parse__container(ctx, max_nesting_depth);
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      val = _ok._0;
    } else {
      return _bind$3;
    }
  } else {
    const _Some = _bind$2;
    val = _Some;
  }
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return ctx.offset >= ctx.end_offset ? new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(val) : _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, 0);
}
function _M0FPC28encoding4utf814encode_2einner(str, bom) {
  return _M0FPC28encoding4utf816encode__utf8__js(str.str, str.start, str.end - str.start | 0, bom);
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
function _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(value, align, limit) {
  if (value < 0 || (align <= 0 || (limit < 0 || value > limit))) {
    return _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS2338;
  } else {
    const rem = value % align | 0;
    if (rem === 0) {
      return { _0: true, _1: value };
    } else {
      const pad = align - rem | 0;
      const headroom = limit - value | 0;
      return pad <= headroom ? { _0: true, _1: value + pad | 0 } : _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS2339;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__proofs33wit__align__up__checked__positive() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(256, 256, 1024);
  const _ok1 = _bind._0;
  const _v1 = _bind._1;
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(257, 256, 1024);
  const _ok2 = _bind$2._0;
  const _v2 = _bind$2._1;
  return _ok1 && (_v1 === 256 && (_ok2 && _v2 === 512));
}
function _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__zero__alignment() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(256, 0, 1024);
  return _bind._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__limit__exceeded() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(1023, 16, 1023);
  return _bind._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__align__up__checked__overflow() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(2147483647, 16, 2147483647);
  return _bind._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(base, index, stride, record_len, cap) {
  if (base < 0 || (index < 0 || (record_len <= 0 || (stride < record_len || (cap < 0 || base > cap))))) {
    return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2355;
  } else {
    const rem_after_base = cap - base | 0;
    if (record_len > rem_after_base) {
      return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2356;
    } else {
      const avail_for_step = rem_after_base - record_len | 0;
      if (index <= (avail_for_step / stride | 0)) {
        const step_bytes = Math.imul(index, stride) | 0;
        return { _0: true, _1: base + step_bytes | 0 };
      } else {
        return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS2357;
      }
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__proofs38wit__checked__record__offset__positive() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 256, 256, 512);
  const _ok = _bind._0;
  const _off = _bind._1;
  return _ok && _off === 256;
}
function _M0FP39hoskinson9jenevelle10v5__proofs39drop__checked__record__offset__cap__511() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 256, 256, 511);
  return _bind._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs48drop__checked__record__offset__product__overflow() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 10000000, 256, 256, 2147483647);
  return _bind._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs42drop__checked__record__offset__bad__stride() {
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 128, 256, 512);
  return _bind._0;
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
function _M0FPC14math3cos(_tmp) {
  return Math.cos(_tmp);
}
function _M0MP39hoskinson9jenevelle7v5__ibl15EnvironmentMode7as__str(self) {
  if (self === 0) {
    return "baked_hdr";
  } else {
    return "analytic_hemisphere_fallback";
  }
}
function _M0FP39hoskinson9jenevelle7v5__ibl21compute__sha256__utf8(text) {
  return _M0FP39hoskinson9jenevelle3idb13sha256__bytes(_M0FPC28encoding4utf814encode_2einner(new _M0TPC16string10StringView(text, 0, text.length), false));
}
function _M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(v) {
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(8);
  let _tmp = 60;
  while (true) {
    const shift = _tmp;
    if (shift >= 0) {
      const nib = Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, v) >> BigInt(shift & 63)) & 15n))) | 0;
      const _p = nib >>> 0 < _M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16N6digitsS2430.length ? _M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16N6digitsS2430.charCodeAt(nib) : $oob();
      _M0IPB13StringBuilderPB6Logger11write__char(buf, _p);
      _tmp = shift - 4 | 0;
      continue;
    } else {
      break;
    }
  }
  return buf.val;
}
function _M0FP39hoskinson9jenevelle7v5__ibl34compute__analytic__profile__digest(profile_id, sky, ground, intensity, up) {
  const _sr = sky._0;
  const _sg = sky._1;
  const _sb = sky._2;
  const _gr = ground._0;
  const _gg = ground._1;
  const _gb = ground._2;
  const _ux = up._0;
  const _uy = up._1;
  const _uz = up._2;
  const s = `v5_ibl_analytic_hemi/1|id=${profile_id}|sky=${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_sr === 0 ? 0n : $f64_reinterpret_i64(_sr))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_sg === 0 ? 0n : $f64_reinterpret_i64(_sg))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_sb === 0 ? 0n : $f64_reinterpret_i64(_sb))}|ground=${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_gr === 0 ? 0n : $f64_reinterpret_i64(_gr))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_gg === 0 ? 0n : $f64_reinterpret_i64(_gg))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_gb === 0 ? 0n : $f64_reinterpret_i64(_gb))}|intensity=${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(intensity === 0 ? 0n : $f64_reinterpret_i64(intensity))}|up=${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_ux === 0 ? 0n : $f64_reinterpret_i64(_ux))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_uy === 0 ? 0n : $f64_reinterpret_i64(_uy))},${_M0FP39hoskinson9jenevelle7v5__ibl17uint64__to__hex16(_uz === 0 ? 0n : $f64_reinterpret_i64(_uz))}`;
  return _M0FP39hoskinson9jenevelle7v5__ibl21compute__sha256__utf8(s);
}
function _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profile() {
  const canonical_sha256 = _M0FP39hoskinson9jenevelle7v5__ibl34compute__analytic__profile__digest("jenevelle.v5.analytic-hemisphere.studio-neutral.v1", _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN3skyS2452, _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN6groundS2453, 1, _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN2upS2454);
  return new _M0TP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile("jenevelle.v5.analytic-hemisphere.studio-neutral.v1", _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN3skyS2452, _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN6groundS2453, 1, _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profileN2upS2454, canonical_sha256);
}
function _M0MP39hoskinson9jenevelle7v5__ibl24ActiveEnvironmentBinding15initial_2einner(fallback) {
  return new _M0TP39hoskinson9jenevelle7v5__ibl24ActiveEnvironmentBinding(1, undefined, undefined, fallback, undefined, undefined);
}
function _M0FP39hoskinson9jenevelle7v5__ibl38audit__active__environment__not__blank(mode, grayball_rgb) {
  const _r = grayball_rgb._0;
  const _g = grayball_rgb._1;
  const _b = grayball_rgb._2;
  if (_r !== _r || (_r > _M0FPB18double__max__value || _r < _M0FPB18double__min__value || (_g !== _g || (_g > _M0FPB18double__max__value || _g < _M0FPB18double__min__value || (_b !== _b || (_b > _M0FPB18double__max__value || _b < _M0FPB18double__min__value || (_r < 0 || (_g < 0 || _b < 0)))))))) {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "environment lighting sample for ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGsE(_string_builder, _M0MP39hoskinson9jenevelle7v5__ibl15EnvironmentMode7as__str(mode));
    const _p$2 = " is non-finite or negative";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE3Err(new _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14InvalidProfile(_string_builder.val));
  }
  if (_r + _g + _b <= 1e-09) {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "blank zero-radiance environment presented under mode ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGsE(_string_builder, _M0MP39hoskinson9jenevelle7v5__ibl15EnvironmentMode7as__str(mode));
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE3Err(new _M0DTP39hoskinson9jenevelle7v5__ibl10V5IblError14InvalidProfile(_string_builder.val));
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle7v5__ibl10V5IblErrorE2Ok(undefined);
}
function _M0MP39hoskinson9jenevelle12v5__lighting5Light10stable__id(self) {
  switch (self.$tag) {
    case 0: {
      const _Directional = self;
      const _l = _Directional._0;
      return _l.stable_id;
    }
    case 1: {
      const _Point = self;
      const _l$2 = _Point._0;
      return _l$2.stable_id;
    }
    case 2: {
      const _Spot = self;
      const _l$3 = _Spot._0;
      return _l$3.stable_id;
    }
    case 3: {
      const _Ambient = self;
      const _l$4 = _Ambient._0;
      return _l$4.stable_id;
    }
    default: {
      const _Hemisphere = self;
      const _l$5 = _Hemisphere._0;
      return _l$5.stable_id;
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, off, v) {
  const _p = v & 255;
  const _bind = _p & 255;
  if (off < 0 || off >= buf.len) {
    $panic();
  }
  buf.buf[off] = _bind;
  const _bind$2 = off + 1 | 0;
  const _p$2 = v >>> 8 & 255;
  const _bind$3 = _p$2 & 255;
  if (_bind$2 < 0 || _bind$2 >= buf.len) {
    $panic();
  }
  buf.buf[_bind$2] = _bind$3;
  const _bind$4 = off + 2 | 0;
  const _p$3 = v >>> 16 & 255;
  const _bind$5 = _p$3 & 255;
  if (_bind$4 < 0 || _bind$4 >= buf.len) {
    $panic();
  }
  buf.buf[_bind$4] = _bind$5;
  const _bind$6 = off + 3 | 0;
  const _p$4 = v >>> 24 & 255;
  const _bind$7 = _p$4 & 255;
  if (_bind$6 < 0 || _bind$6 >= buf.len) {
    $panic();
  }
  buf.buf[_bind$6] = _bind$7;
}
function _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, off, v) {
  const _p = Math.fround(v);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, off, $i32_reinterpret_f32(_p === Math.fround(0) ? Math.fround(0) : _p));
}
function _M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(x) {
  return !(x !== x) && !(x > _M0FPB18double__max__value || x < _M0FPB18double__min__value);
}
function _M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(v) {
  return _M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(v.x) && (_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(v.y) && _M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(v.z));
}
function _M0FP39hoskinson9jenevelle12v5__lighting16vec3__length__sq(v) {
  return v.x * v.x + v.y * v.y + v.z * v.z;
}
function _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(v) {
  if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(v)) {
    return _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2496;
  }
  const len_sq = _M0FP39hoskinson9jenevelle12v5__lighting16vec3__length__sq(v);
  if (len_sq <= 1e-24) {
    return _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalizeN6constrS2498;
  }
  const inv = 1 / Math.sqrt(len_sq);
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting4Vec3RP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(v.x * inv, v.y * inv, v.z * inv));
}
function _M0FP39hoskinson9jenevelle12v5__lighting15validate__light(light) {
  switch (light.$tag) {
    case 0: {
      const _Directional = light;
      const _l = _Directional._0;
      if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l.color_linear) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l.intensity) || !_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l.emission_direction))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2503;
      }
      if (_l.color_linear.x < 0 || (_l.color_linear.y < 0 || (_l.color_linear.z < 0 || _l.intensity < 0))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2505;
      }
      const _bind = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l.emission_direction);
      if (_bind.$tag === 1) {
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(undefined);
      } else {
        const _Err = _bind;
        const _e = _Err._0;
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
    }
    case 1: {
      const _Point = light;
      const _l$2 = _Point._0;
      if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$2.position) || (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$2.color_linear) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$2.intensity) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$2.range) || !_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$2.shadow_near))))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2507;
      }
      if (_l$2.color_linear.x < 0 || (_l$2.color_linear.y < 0 || (_l$2.color_linear.z < 0 || (_l$2.intensity < 0 || _l$2.range < 0)))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2509;
      }
      if (_l$2.casts_shadow && (_l$2.shadow_near <= 0 || _l$2.range > 0 && _l$2.shadow_near >= _l$2.range)) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2511;
      }
      return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(undefined);
    }
    case 2: {
      const _Spot = light;
      const _l$3 = _Spot._0;
      if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$3.position) || (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$3.emission_direction) || (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$3.color_linear) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$3.intensity) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$3.range) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$3.inner_cone_angle) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$3.outer_cone_angle) || !_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$3.shadow_near)))))))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2513;
      }
      if (_l$3.color_linear.x < 0 || (_l$3.color_linear.y < 0 || (_l$3.color_linear.z < 0 || (_l$3.intensity < 0 || _l$3.range < 0)))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2515;
      }
      if (_l$3.inner_cone_angle < 0 || (_l$3.outer_cone_angle <= _l$3.inner_cone_angle || _l$3.outer_cone_angle > 1.57079632679489656)) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2517;
      }
      if (_l$3.casts_shadow && (_l$3.shadow_near <= 0 || _l$3.range > 0 && _l$3.shadow_near >= _l$3.range)) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2519;
      }
      const _bind$2 = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l$3.emission_direction);
      if (_bind$2.$tag === 1) {
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(undefined);
      } else {
        const _Err = _bind$2;
        const _e = _Err._0;
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
    }
    case 3: {
      const _Ambient = light;
      const _l$4 = _Ambient._0;
      if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$4.color_linear) || !_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$4.intensity)) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2521;
      }
      if (_l$4.color_linear.x < 0 || (_l$4.color_linear.y < 0 || (_l$4.color_linear.z < 0 || _l$4.intensity < 0))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2523;
      }
      return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(undefined);
    }
    default: {
      const _Hemisphere = light;
      const _l$5 = _Hemisphere._0;
      if (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$5.sky_color_linear) || (!_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$5.ground_color_linear) || (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(_l$5.intensity) || !_M0FP39hoskinson9jenevelle12v5__lighting16vec3__is__finite(_l$5.up_direction)))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2525;
      }
      if (_l$5.sky_color_linear.x < 0 || (_l$5.sky_color_linear.y < 0 || (_l$5.sky_color_linear.z < 0 || (_l$5.ground_color_linear.x < 0 || (_l$5.ground_color_linear.y < 0 || (_l$5.ground_color_linear.z < 0 || _l$5.intensity < 0)))))) {
        return _M0FP39hoskinson9jenevelle12v5__lighting15validate__lightN6constrS2527;
      }
      const _bind$3 = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l$5.up_direction);
      if (_bind$3.$tag === 1) {
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(undefined);
      } else {
        const _Err = _bind$3;
        const _e = _Err._0;
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__lighting24pack__light__record__80b(light, shadow_slot) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__lighting15validate__light(light);
  if (_bind.$tag === 1) {
  } else {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
  }
  const buf = _M0MPC15array5Array4makeGyE(80, 0);
  switch (light.$tag) {
    case 0: {
      const _Directional = light;
      const _l = _Directional._0;
      const _bind$2 = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l.emission_direction);
      let dir;
      if (_bind$2.$tag === 1) {
        const _Ok = _bind$2;
        dir = _Ok._0;
      } else {
        const _Err = _bind$2;
        const _e = _Err._0;
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 0, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 4, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 8, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 12, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, _l.color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, _l.color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, _l.color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, _l.intensity);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 32, dir.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 36, dir.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 40, dir.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 44, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 48, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 52, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 56, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 60, 0);
      let flags = 2;
      if (_l.casts_shadow) {
        flags = flags | 1;
      }
      if (_l.csm_enabled) {
        flags = flags | 4;
      }
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 64, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 68, _l.stable_id);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 72, shadow_slot);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 76, flags);
      break;
    }
    case 1: {
      const _Point = light;
      const _l$2 = _Point._0;
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 0, _l$2.position.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 4, _l$2.position.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 8, _l$2.position.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 12, _l$2.range);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, _l$2.color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, _l$2.color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, _l$2.color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, _l$2.intensity);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 32, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 36, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 40, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 44, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 48, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 52, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 56, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 60, 0);
      let flags$2 = 0;
      if (_l$2.casts_shadow) {
        flags$2 = flags$2 | 1;
      }
      if (_l$2.range === 0) {
        flags$2 = flags$2 | 2;
      }
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 64, 1);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 68, _l$2.stable_id);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 72, shadow_slot);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 76, flags$2);
      break;
    }
    case 2: {
      const _Spot = light;
      const _l$3 = _Spot._0;
      const _bind$3 = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l$3.emission_direction);
      let dir$2;
      if (_bind$3.$tag === 1) {
        const _Ok = _bind$3;
        dir$2 = _Ok._0;
      } else {
        const _Err = _bind$3;
        const _e = _Err._0;
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      const outer_cos = _M0FPC14math3cos(_l$3.outer_cone_angle);
      const inner_cos = _M0FPC14math3cos(_l$3.inner_cone_angle);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 0, _l$3.position.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 4, _l$3.position.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 8, _l$3.position.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 12, _l$3.range);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, _l$3.color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, _l$3.color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, _l$3.color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, _l$3.intensity);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 32, dir$2.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 36, dir$2.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 40, dir$2.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 44, outer_cos);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 48, inner_cos);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 52, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 56, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 60, 0);
      let flags$3 = 0;
      if (_l$3.casts_shadow) {
        flags$3 = flags$3 | 1;
      }
      if (_l$3.range === 0) {
        flags$3 = flags$3 | 2;
      }
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 64, 2);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 68, _l$3.stable_id);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 72, shadow_slot);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 76, flags$3);
      break;
    }
    case 3: {
      const _Ambient = light;
      const _l$4 = _Ambient._0;
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 0, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 4, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 8, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 12, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, _l$4.color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, _l$4.color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, _l$4.color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, _l$4.intensity);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 32, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 36, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 40, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 44, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 48, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 52, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 56, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 60, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 64, 3);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 68, _l$4.stable_id);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 72, -1);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 76, 0);
      break;
    }
    default: {
      const _Hemisphere = light;
      const _l$5 = _Hemisphere._0;
      const _bind$4 = _M0FP39hoskinson9jenevelle12v5__lighting15vec3__normalize(_l$5.up_direction);
      let up;
      if (_bind$4.$tag === 1) {
        const _Ok = _bind$4;
        up = _Ok._0;
      } else {
        const _Err = _bind$4;
        const _e = _Err._0;
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 0, _l$5.ground_color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 4, _l$5.ground_color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 8, _l$5.ground_color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 12, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, _l$5.sky_color_linear.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, _l$5.sky_color_linear.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, _l$5.sky_color_linear.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, _l$5.intensity);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 32, up.x);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 36, up.y);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 40, up.z);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 44, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 48, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 52, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 56, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 60, 0);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 64, 4);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 68, _l$5.stable_id);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 72, -1);
      _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 76, 0);
    }
  }
  return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(_M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(buf.buf, 0, buf.len)));
}
function _M0FP39hoskinson9jenevelle12v5__lighting11vec3__scale(v, s) {
  return new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(v.x * s, v.y * s, v.z * s);
}
function _M0FP39hoskinson9jenevelle12v5__lighting9vec3__add(a, b) {
  return new _M0TP39hoskinson9jenevelle12v5__lighting4Vec3(a.x + b.x, a.y + b.y, a.z + b.z);
}
function _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importance(score, scale) {
  if (!_M0FP39hoskinson9jenevelle12v5__lighting18double__is__finite(score) || score < 0) {
    return _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2595;
  }
  if (scale <= 0) {
    return _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importanceN6constrS2597;
  }
  const capped = score < 0 ? 0 : score > 65535 ? 65535 : score;
  const scaled = _M0MPC16double6Double5floor(capped * (scale + 0));
  const clamped = scaled > 4294967295 ? 4294967295 : scaled;
  return new _M0DTPB6ResultGjRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(_M0MPC16double6Double8to__uint(clamped));
}
function _M0FP39hoskinson9jenevelle12v5__lighting28sphere__visible__in__frustum(frustum, center, radius) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < frustum.planes.length) {
      const _tmp$2 = frustum.planes;
      const p = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      const _p = p.normal;
      const dist = _p.x * center.x + _p.y * center.y + _p.z * center.z + p.d;
      if (dist < -radius) {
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
function _M0FP39hoskinson9jenevelle12v5__lighting27light__visible__in__frustum(light, frustum) {
  if (frustum === undefined) {
    return true;
  } else {
    const _Some = frustum;
    const _f = _Some;
    switch (light.$tag) {
      case 0: {
        return true;
      }
      case 3: {
        return true;
      }
      case 4: {
        return true;
      }
      case 1: {
        const _Point = light;
        const _l = _Point._0;
        return _l.range <= 0 ? true : _M0FP39hoskinson9jenevelle12v5__lighting28sphere__visible__in__frustum(_f, _l.position, _l.range);
      }
      default: {
        const _Spot = light;
        const _l$2 = _Spot._0;
        return _l$2.range <= 0 ? true : _M0FP39hoskinson9jenevelle12v5__lighting28sphere__visible__in__frustum(_f, _l$2.position, _l$2.range);
      }
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__lighting30selected__light__comes__before(a, b) {
  if (a.declared_priority !== b.declared_priority) {
    return a.declared_priority > b.declared_priority;
  }
  if (a.quantized_importance !== b.quantized_importance) {
    return a.quantized_importance >>> 0 > b.quantized_importance >>> 0;
  }
  return _M0MP39hoskinson9jenevelle12v5__lighting5Light10stable__id(a.light) >>> 0 < _M0MP39hoskinson9jenevelle12v5__lighting5Light10stable__id(b.light) >>> 0;
}
function _M0FP39hoskinson9jenevelle12v5__lighting37sort__selected__lights__deterministic(items) {
  const n = items.len;
  let _tmp = 1;
  while (true) {
    const i = _tmp;
    if (i < n) {
      if (i < 0 || i >= items.len) {
        $panic();
      }
      const key = items.buf[i];
      let j = i;
      while (true) {
        let _tmp$2;
        if (j > 0) {
          const _bind = j - 1 | 0;
          if (_bind < 0 || _bind >= items.len) {
            $panic();
          }
          _tmp$2 = _M0FP39hoskinson9jenevelle12v5__lighting30selected__light__comes__before(key, items.buf[_bind]);
        } else {
          _tmp$2 = false;
        }
        if (_tmp$2) {
          const _bind = j;
          const _bind$2 = j - 1 | 0;
          if (_bind$2 < 0 || _bind$2 >= items.len) {
            $panic();
          }
          const _bind$3 = items.buf[_bind$2];
          if (_bind < 0 || _bind >= items.len) {
            $panic();
          }
          items.buf[_bind] = _bind$3;
          j = j - 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind = j;
      if (_bind < 0 || _bind >= items.len) {
        $panic();
      }
      items.buf[_bind] = key;
      _tmp = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__lighting35compute__effective__light__capacity(profile) {
  if (profile.max_lights < 0 || profile.importance_quant_scale <= 0) {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError20InvalidBudgetProfile(profile.profile_id));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(0, 32, profile.max_ubo_bytes) || !_M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(0, 32, profile.max_allocation_bytes)) {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError20InvalidBudgetProfile(profile.profile_id));
  }
  let used = 32;
  let cap = 0;
  while (true) {
    if (cap < profile.max_lights && (_M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(used, 80, profile.max_ubo_bytes) && _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(used, 80, profile.max_allocation_bytes))) {
      used = used + 80 | 0;
      cap = cap + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(cap);
}
function _M0FP39hoskinson9jenevelle12v5__lighting45select__bounded__light__list__for__generation(entries, frustum, profile, active_generation, owner_generation) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__lighting35compute__effective__light__capacity(profile);
  let effective_capacity;
  if (_bind.$tag === 1) {
    const _Ok = _bind;
    effective_capacity = _Ok._0;
  } else {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
  }
  const seen_ids = new _M0TPB5ArrayGjE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < entries.len) {
      if (i < 0 || i >= entries.len) {
        $panic();
      }
      const entry = entries.buf[i];
      const _bind$2 = _M0FP39hoskinson9jenevelle12v5__lighting15validate__light(entry.light);
      if (_bind$2.$tag === 1) {
      } else {
        const _Err = _bind$2;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      const id = _M0MP39hoskinson9jenevelle12v5__lighting5Light10stable__id(entry.light);
      let _tmp$2 = 0;
      while (true) {
        const j = _tmp$2;
        if (j < seen_ids.len) {
          if (j < 0 || j >= seen_ids.len) {
            $panic();
          }
          if (seen_ids.buf[j] === id) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError17DuplicateStableId(id));
          }
          _tmp$2 = j + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _M0MPC15array5Array4pushGjE(seen_ids, id);
      const _bind$3 = _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importance(entry.importance_score, profile.importance_quant_scale);
      if (_bind$3.$tag === 1) {
      } else {
        const _Err = _bind$3;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const visible = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__lighting13SelectedLightE([], 0);
  let culled_count = 0;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < entries.len) {
      if (i < 0 || i >= entries.len) {
        $panic();
      }
      const entry = entries.buf[i];
      if (!entry.enabled || !_M0FP39hoskinson9jenevelle12v5__lighting27light__visible__in__frustum(entry.light, frustum)) {
        culled_count = culled_count + 1 | 0;
      } else {
        const _bind$2 = _M0FP39hoskinson9jenevelle12v5__lighting20quantize__importance(entry.importance_score, profile.importance_quant_scale);
        let q;
        if (_bind$2.$tag === 1) {
          const _Ok = _bind$2;
          q = _Ok._0;
        } else {
          const _Err = _bind$2;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(visible, new _M0TP39hoskinson9jenevelle12v5__lighting13SelectedLight(entry.light, entry.declared_priority, q, -1));
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0FP39hoskinson9jenevelle12v5__lighting37sort__selected__lights__deterministic(visible);
  const visible_count = visible.len;
  let used_bytes = 32;
  const selected = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__lighting13SelectedLightE([], 0);
  const selected_ids = new _M0TPB5ArrayGjE([], 0);
  let ambient_sum = _M0FP39hoskinson9jenevelle12v5__lighting10vec3__zeroN6recordS2591;
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp$3;
    if (i < visible_count) {
      if (selected.len >= profile.max_lights) {
        break;
      }
      if (!_M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(used_bytes, 80, profile.max_ubo_bytes) || !_M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(used_bytes, 80, profile.max_allocation_bytes)) {
        break;
      }
      if (i < 0 || i >= visible.len) {
        $panic();
      }
      const item = visible.buf[i];
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(selected, item);
      _M0MPC15array5Array4pushGjE(selected_ids, _M0MP39hoskinson9jenevelle12v5__lighting5Light10stable__id(item.light));
      used_bytes = used_bytes + 80 | 0;
      const _bind$2 = item.light;
      if (_bind$2.$tag === 3) {
        const _Ambient = _bind$2;
        const _a = _Ambient._0;
        ambient_sum = _M0FP39hoskinson9jenevelle12v5__lighting9vec3__add(ambient_sum, _M0FP39hoskinson9jenevelle12v5__lighting11vec3__scale(_a.color_linear, _a.intensity));
      }
      _tmp$3 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const take_count = selected.len;
  const overflow_count = visible_count - take_count | 0;
  const total_upload_bytes = used_bytes;
  if (take_count === 0) {
    if (!_M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(active_generation, owner_generation, active_generation, 0, 32, 32, 1, 33)) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError23SliceOwnershipViolation(active_generation, owner_generation));
    }
  } else {
    let _tmp$4 = 0;
    while (true) {
      const i = _tmp$4;
      if (i < take_count) {
        const off_i = 32 + (Math.imul(i, 80) | 0) | 0;
        if (!_M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(active_generation, owner_generation, owner_generation, 0, 32, off_i, 80, total_upload_bytes)) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError23SliceOwnershipViolation(0, off_i));
        }
        let _tmp$5 = 0;
        while (true) {
          const j = _tmp$5;
          if (j < i) {
            const off_j = 32 + (Math.imul(j, 80) | 0) | 0;
            if (!_M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(active_generation, owner_generation, owner_generation, off_j, 80, off_i, 80, total_upload_bytes)) {
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__lighting13LightingError23SliceOwnershipViolation(off_j, off_i));
            }
            _tmp$5 = j + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        _tmp$4 = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  const buf = _M0MPC15array5Array4makeGyE(total_upload_bytes, 0);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 0, take_count);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 4, overflow_count);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 8, 0);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__u32__le(buf, 12, 0);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 16, ambient_sum.x);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 20, ambient_sum.y);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 24, ambient_sum.z);
  _M0FP39hoskinson9jenevelle12v5__lighting12put__f32__le(buf, 28, 0);
  let _tmp$4 = 0;
  while (true) {
    const i = _tmp$4;
    if (i < take_count) {
      if (i < 0 || i >= selected.len) {
        $panic();
      }
      const _tmp$5 = selected.buf[i].light;
      if (i < 0 || i >= selected.len) {
        $panic();
      }
      const _bind$2 = _M0FP39hoskinson9jenevelle12v5__lighting24pack__light__record__80b(_tmp$5, selected.buf[i].shadow_slot);
      let rec;
      if (_bind$2.$tag === 1) {
        const _Ok = _bind$2;
        rec = _Ok._0;
      } else {
        const _Err = _bind$2;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE3Err(_e);
      }
      const dst_base = 32 + (Math.imul(i, 80) | 0) | 0;
      let _tmp$6 = 0;
      while (true) {
        const b = _tmp$6;
        if (b < 80) {
          const _bind$3 = dst_base + b | 0;
          const _bind$4 = b >>> 0 < rec.length ? rec[b] : $oob();
          if (_bind$3 < 0 || _bind$3 >= buf.len) {
            $panic();
          }
          buf.buf[_bind$3] = _bind$4;
          _tmp$6 = b + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$4 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__lighting9LightListRP39hoskinson9jenevelle12v5__lighting13LightingErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__lighting9LightList(active_generation, owner_generation, selected, selected_ids, effective_capacity, visible_count, culled_count, overflow_count, ambient_sum, 32, 80, total_upload_bytes, _M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(buf.buf, 0, buf.len))));
}
function _M0FP39hoskinson9jenevelle11v5__lookdev23all__required__fixtures() {
  return new _M0TPB5ArrayGRP39hoskinson9jenevelle11v5__lookdev11FixtureKindE([0, 1, 2, 3, 4], 5);
}
function _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forward() {
  return new _M0TP39hoskinson9jenevelle11v5__lookdev24Rc4RoundTripCarryForward("jenevelle-v4-rt-paired-criteria/1", "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22", "e5da48d1c182de7c9427af045d343fa125581081e16372a128f9bc3fc8645020", new _M0TPB5ArrayGRP39hoskinson9jenevelle11v5__lookdev14RationalSampleE([_M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2702, _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2703, _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2704, _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forwardN6recordS2705], 4), 0.005, 0.05, 0.9, 3, 8, new _M0TPB5ArrayGsE(["wrong_scene_revision", "wrong_clip_id", "wrong_artifact_digest", "perturbed_joint_pose"], 4));
}
function _M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(_x_1334, _x_1335) {
  switch (_x_1334) {
    case 0: {
      if (_x_1335 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1335 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1335 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_1335 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_1335 === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_1335 === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_1335 === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_1335 === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      if (_x_1335 === 8) {
        return true;
      } else {
        return false;
      }
    }
    case 9: {
      if (_x_1335 === 9) {
        return true;
      } else {
        return false;
      }
    }
    case 10: {
      if (_x_1335 === 10) {
        return true;
      } else {
        return false;
      }
    }
    case 11: {
      if (_x_1335 === 11) {
        return true;
      } else {
        return false;
      }
    }
    case 12: {
      if (_x_1335 === 12) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1335 === 13) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle12v5__material9AlphaModePB2Eq5equal(_x_1232, _x_1233) {
  switch (_x_1232) {
    case 0: {
      if (_x_1233 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1233 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1233 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(v) {
  const _p = Math.fround(v);
  return _p === Math.fround(0) ? Math.fround(0) : _p;
}
function _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(x, y, z) {
  return new _M0TP39hoskinson9jenevelle12v5__material7Vec3F32(_M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(x), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(y), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(z));
}
function _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(x, y, z, w) {
  return new _M0TP39hoskinson9jenevelle12v5__material7Vec4F32(x === Math.fround(0) ? Math.fround(0) : x, y === Math.fround(0) ? Math.fround(0) : y, z === Math.fround(0) ? Math.fround(0) : z, w === Math.fround(0) ? Math.fround(0) : w);
}
function _M0MP39hoskinson9jenevelle12v5__material7Vec4F3213from__doubles(x, y, z, w) {
  return new _M0TP39hoskinson9jenevelle12v5__material7Vec4F32(_M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(x), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(y), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(z), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(w));
}
function _M0MP39hoskinson9jenevelle12v5__material9AlphaMode7as__u32(self) {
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
function _M0MP39hoskinson9jenevelle12v5__material9AlphaMode13as__gltf__str(self) {
  switch (self) {
    case 0: {
      return "OPAQUE";
    }
    case 1: {
      return "MASK";
    }
    default: {
      return "BLEND";
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(kind, field_path, message, extension_name) {
  return new _M0TP39hoskinson9jenevelle12v5__material15MaterialRefusal(kind, field_path, extension_name, message);
}
function _M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(kind, field_path, message, extension_name$46$opt) {
  let extension_name;
  if (extension_name$46$opt.$tag === 1) {
    const _Some = extension_name$46$opt;
    extension_name = _Some._0;
  } else {
    extension_name = undefined;
  }
  return _M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(kind, field_path, message, extension_name);
}
function _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__str(raw, field_path) {
  switch (raw) {
    case "OPAQUE": {
      return _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2735;
    }
    case "MASK": {
      return _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2736;
    }
    case "BLEND": {
      return _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__strN6constrS2737;
    }
    default: {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9AlphaModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(4, field_path, `Invalid glTF alphaMode '${raw}' (expected OPAQUE, MASK, or BLEND)`, _M0DTPC16option6OptionGOsE4None__));
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__material11TextureSlot5index(self) {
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
    case 9: {
      return 9;
    }
    case 10: {
      return 10;
    }
    case 11: {
      return 11;
    }
    case 12: {
      return 12;
    }
    default: {
      return 13;
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__material11TextureSlot13presence__bit(self) {
  return 1 << _M0MP39hoskinson9jenevelle12v5__material11TextureSlot5index(self);
}
function _M0MP39hoskinson9jenevelle12v5__material11TextureSlot7as__str(self) {
  switch (self) {
    case 0: {
      return "baseColorTexture";
    }
    case 1: {
      return "metallicRoughnessTexture";
    }
    case 2: {
      return "normalTexture";
    }
    case 3: {
      return "occlusionTexture";
    }
    case 4: {
      return "emissiveTexture";
    }
    case 5: {
      return "clearcoatTexture";
    }
    case 6: {
      return "clearcoatRoughnessTexture";
    }
    case 7: {
      return "clearcoatNormalTexture";
    }
    case 8: {
      return "transmissionTexture";
    }
    case 9: {
      return "thicknessTexture";
    }
    case 10: {
      return "specularTexture";
    }
    case 11: {
      return "specularColorTexture";
    }
    case 12: {
      return "sheenColorTexture";
    }
    default: {
      return "sheenRoughnessTexture";
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__code(code, field_path) {
  return code === 33071 ? _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2743 : code === 33648 ? _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2744 : code === 10497 ? _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__codeN6constrS2745 : new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material15SamplerWrapModeRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(4, field_path, "Invalid glTF sampler wrap mode (expected 33071, 33648, or 10497)", _M0DTPC16option6OptionGOsE4None__));
}
function _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__code(code, field_path) {
  return code === 9728 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__codeN6constrS2748 : code === 9729 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__codeN6constrS2749 : new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMagFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(4, field_path, "Invalid glTF sampler magFilter (expected 9728 or 9729)", _M0DTPC16option6OptionGOsE4None__));
}
function _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__code(code, field_path) {
  return code === 9728 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2752 : code === 9729 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2753 : code === 9984 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2754 : code === 9985 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2755 : code === 9986 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2756 : code === 9987 ? _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__codeN6constrS2757 : new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material16SamplerMinFilterRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(4, field_path, "Invalid glTF sampler minFilter (expected 9728, 9729, or 9984..9987)", _M0DTPC16option6OptionGOsE4None__));
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(self, flag) {
  return new _M0TP39hoskinson9jenevelle12v5__material14ExtensionFlags((self.bits | flag) & 511);
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags14has__clearcoat(self) {
  return (self.bits & 2) === 2;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags17has__transmission(self) {
  return (self.bits & 4) === 4;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags11has__volume(self) {
  return (self.bits & 8) === 8;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags8has__ior(self) {
  return (self.bits & 16) === 16;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags13has__specular(self) {
  return (self.bits & 32) === 32;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__sheen(self) {
  return (self.bits & 64) === 64;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags23has__emissive__strength(self) {
  return (self.bits & 128) === 128;
}
function _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__unlit(self) {
  return (self.bits & 256) === 256;
}
function _M0MP39hoskinson9jenevelle12v5__material14SlotIndexTable11slot__index(self, slot) {
  switch (slot) {
    case 0: {
      return self.base_color;
    }
    case 1: {
      return self.metallic_roughness;
    }
    case 2: {
      return self.normal;
    }
    case 3: {
      return self.occlusion;
    }
    case 4: {
      return self.emissive;
    }
    case 5: {
      return self.clearcoat;
    }
    case 6: {
      return self.clearcoat_roughness;
    }
    case 7: {
      return self.clearcoat_normal;
    }
    case 8: {
      return self.transmission;
    }
    case 9: {
      return self.thickness;
    }
    case 10: {
      return self.specular_factor;
    }
    case 11: {
      return self.specular_color;
    }
    case 12: {
      return self.sheen_color;
    }
    default: {
      return self.sheen_roughness;
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR13default__core() {
  return new _M0TP39hoskinson9jenevelle12v5__material10MaterialIR("", _M0MP39hoskinson9jenevelle12v5__material7Vec4F3213from__doubles(1, 1, 1, 1), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(0, 0, 0), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), 0, _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0.5), false, _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1.5), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(1, 1, 1), _M0DTPC16option6OptionGfE4None__, _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(1), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(1, 1, 1), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(0, 0, 0), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(0), _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags4noneN6recordS2761, 16384, 0, _M0MP39hoskinson9jenevelle12v5__material14SlotIndexTable11all__absentN6recordS2774, new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material9UvBindingE([], 0), _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired__, new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material15DegradationNoteE([], 0));
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR19feature__flags__u32(self) {
  let flags = 0;
  if (self.double_sided) {
    flags = flags | 1;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__unlit(self.extension_flags)) {
    flags = flags | 2;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags14has__clearcoat(self.extension_flags)) {
    flags = flags | 4;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags17has__transmission(self.extension_flags)) {
    flags = flags | 8;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags11has__volume(self.extension_flags)) {
    flags = flags | 16;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags8has__ior(self.extension_flags)) {
    flags = flags | 32;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags13has__specular(self.extension_flags)) {
    flags = flags | 64;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__sheen(self.extension_flags)) {
    flags = flags | 128;
  }
  if (_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags23has__emissive__strength(self.extension_flags)) {
    flags = flags | 256;
  }
  return flags;
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR11slot__index(self, slot) {
  return _M0MP39hoskinson9jenevelle12v5__material14SlotIndexTable11slot__index(self.slot_indices, slot);
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(self, slot) {
  return _M0MP39hoskinson9jenevelle12v5__material10MaterialIR11slot__index(self, slot) !== -1;
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR22uv__bindings__snapshot(self) {
  const out = _M0MPC15array5Array13Array_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(self.uv_bindings.len);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < self.uv_bindings.len) {
      const _bind = self.uv_bindings;
      if (i < 0 || i >= _bind.len) {
        $panic();
      }
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(out, _bind.buf[i]);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return out;
}
function _M0MP39hoskinson9jenevelle12v5__material10MaterialIR11ubo__fields(self) {
  const zero_vec4 = _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(Math.fround(0), Math.fround(0), Math.fround(0), Math.fround(0));
  const _bind = self.attenuation_distance;
  let finite_dist;
  if (_bind.$tag === 1) {
    const _Some = _bind;
    const _d = _Some._0;
    finite_dist = _d === Math.fround(0) ? Math.fround(0) : _d;
  } else {
    finite_dist = Math.fround(0);
  }
  return new _M0TP39hoskinson9jenevelle12v5__material17MaterialUboFields(self.base_color_factor, _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.emissive_factor.x, self.emissive_factor.y, self.emissive_factor.z, self.emissive_strength), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.metallic_factor, self.roughness_factor, self.normal_scale, self.occlusion_strength), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.alpha_cutoff, self.ior, self.transmission_factor, self.thickness_factor), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.attenuation_color.x, self.attenuation_color.y, self.attenuation_color.z, finite_dist), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.clearcoat_factor, self.clearcoat_roughness, self.clearcoat_normal_scale, self.specular_factor), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.specular_color_factor.x, self.specular_color_factor.y, self.specular_color_factor.z, self.sheen_roughness_factor), _M0MP39hoskinson9jenevelle12v5__material7Vec4F323new(self.sheen_color_factor.x, self.sheen_color_factor.y, self.sheen_color_factor.z, Math.fround(0)), _M0MP39hoskinson9jenevelle12v5__material10MaterialIR19feature__flags__u32(self), _M0MP39hoskinson9jenevelle12v5__material9AlphaMode7as__u32(self.alpha_mode), self.presence_flags, self.uv_table_base, self.slot_indices, zero_vec4, zero_vec4, zero_vec4);
}
function _M0FP39hoskinson9jenevelle12v5__material18is__finite__double(v) {
  return !(v !== v) && !(v > _M0FPB18double__max__value || v < _M0FPB18double__min__value);
}
function _M0FP39hoskinson9jenevelle12v5__material8det__sin(x) {
  const scaled = x * 0.159154943091895346;
  const k = scaled >= 0 ? _M0MPC16double6Double5trunc(scaled + 0.5) : _M0MPC16double6Double5trunc(scaled - 0.5);
  let r = x - k * 6.28318530717958623;
  if (r > 1.57079632679489656) {
    r = 3.14159265358979312 - r;
  } else {
    if (r < -1.57079632679489656) {
      r = -3.14159265358979312 - r;
    }
  }
  const r2 = r * r;
  return r * (1 + r2 * (-0.166666666666666657 + r2 * (0.00833333333333333322 + r2 * (-0.000198412698412698413 + r2 * (2.75573192239858925e-06 + r2 * (-2.50521083854417202e-08 + r2 * 1.60590438368216133e-10))))));
}
function _M0FP39hoskinson9jenevelle12v5__material8det__cos(x) {
  return _M0FP39hoskinson9jenevelle12v5__material8det__sin(x + 1.57079632679489656);
}
function _M0FP39hoskinson9jenevelle12v5__material13check__finite(v, field_path, extension_name) {
  return _M0FP39hoskinson9jenevelle12v5__material18is__finite__double(v) ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(v) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(2, field_path, "Expected finite numeric value (NaN/Inf refused)", extension_name));
}
function _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(v, lo, hi, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material13check__finite(v, field_path, extension_name);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    const _x = _Ok._0;
    return _x < lo || _x > hi ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(3, field_path, "Value outside allowed closed glTF range", extension_name)) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_x);
  }
}
function _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(v, lo, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material13check__finite(v, field_path, extension_name);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    const _x = _Ok._0;
    return _x < lo ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(3, field_path, "Value below glTF inclusive minimum", extension_name)) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_x);
  }
}
function _M0FP39hoskinson9jenevelle12v5__material21check__min__exclusive(v, lo, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material13check__finite(v, field_path, extension_name);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    const _x = _Ok._0;
    return _x <= lo ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(3, field_path, "Value must be strictly greater than glTF exclusive minimum", extension_name)) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_x);
  }
}
function _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__ior(ior, field_path) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material13check__finite(ior, field_path, _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__iorN6constrS2838);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    const _x = _Ok._0;
    if (_x === 0 || _x >= 1) {
      const ratio = (_x - 1) / (_x + 1);
      return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(ratio * ratio);
    } else {
      return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(3, field_path, "KHR_materials_ior.ior must be 0.0 or >= 1.0", _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__iorN6constrS2839));
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__name(name) {
  switch (name) {
    case "KHR_texture_transform": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2848;
    }
    case "KHR_materials_clearcoat": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2849;
    }
    case "KHR_materials_transmission": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2850;
    }
    case "KHR_materials_volume": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2851;
    }
    case "KHR_materials_ior": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2852;
    }
    case "KHR_materials_specular": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2853;
    }
    case "KHR_materials_sheen": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2854;
    }
    case "KHR_materials_emissive_strength": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2855;
    }
    case "KHR_materials_unlit": {
      return _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__nameN6constrS2856;
    }
    default: {
      return undefined;
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__name(name);
  return !(_bind === undefined);
}
function _M0FP39hoskinson9jenevelle12v5__material30validate__required__extensions(extensions_required) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < extensions_required.len) {
      if (i < 0 || i >= extensions_required.len) {
        $panic();
      }
      const ext = extensions_required.buf[i];
      if (!_M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(ext)) {
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(0, `extensionsRequired[${_M0MPC13int3Int18to__string_2einner(i, 10)}]`, `Unsupported required glTF material extension: ${ext}`, ext));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(undefined);
}
function _M0FP39hoskinson9jenevelle12v5__material30classify__optional__extensions(optional_extensions, material_field_prefix) {
  const notes = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material15DegradationNoteE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < optional_extensions.len) {
      if (i < 0 || i >= optional_extensions.len) {
        $panic();
      }
      const ext = optional_extensions.buf[i];
      if (!_M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(ext)) {
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(notes, new _M0TP39hoskinson9jenevelle12v5__material15DegradationNote(0, `${material_field_prefix}.extensions.${ext}`, ext, "Unknown optional extension ignored; using interoperable core material"));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return notes;
}
function _M0FP39hoskinson9jenevelle12v5__material19slot__channel__spec(slot) {
  switch (slot) {
    case 0: {
      return new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(0, 0, "pbrMetallicRoughness.baseColorTexture", 1, 0, 6, 1, 144, undefined);
    }
    case 1: {
      return new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(1, 1, "pbrMetallicRoughness.metallicRoughnessTexture", 0, 0, 4, 24, 148, undefined);
    }
    case 2: {
      return new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(2, 2, "normalTexture", 0, 0, 5, 2, 152, undefined);
    }
    case 3: {
      return new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(3, 3, "occlusionTexture", 0, 0, 0, 4, 156, undefined);
    }
    case 4: {
      return new _M0TP39hoskinson9jenevelle12v5__material15SlotChannelSpec(4, 4, "emissiveTexture", 1, 0, 5, 1, 160, undefined);
    }
    case 5: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2871;
    }
    case 6: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2873;
    }
    case 7: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2875;
    }
    case 8: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2877;
    }
    case 9: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2879;
    }
    case 10: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2881;
    }
    case 11: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2883;
    }
    case 12: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2885;
    }
    default: {
      return _M0FP39hoskinson9jenevelle12v5__material19slot__channel__specN6recordS2887;
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__material23select__tangent__source(normal_uv_binding, has_valid_gltf_tangents, normal_uv_degenerate, field_path) {
  if (normal_uv_binding === undefined) {
    return { _0: _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode11NotRequired__, _1: undefined };
  } else {
    const _Some = normal_uv_binding;
    const _binding = _Some;
    return has_valid_gltf_tangents ? { _0: _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19SuppliedGltfTangent__, _1: undefined } : normal_uv_degenerate ? { _0: _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode22NeutralTangentFallback__, _1: new _M0TP39hoskinson9jenevelle12v5__material15DegradationNote(1, field_path, undefined, `Degenerate UVs on normal map effective UV set ${_M0MPC14uint4UInt18to__string_2einner(_binding.uv_set, 10)}; using neutral tangent fallback`) } : { _0: new _M0DTP39hoskinson9jenevelle12v5__material17TangentSourceMode19MikkTSpaceGenerated(_binding.uv_set), _1: undefined };
  }
}
function _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rows(offset_u, offset_v, rotation_rad, scale_u, scale_v, field_path) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material13check__finite(offset_u, `${field_path}.offset[0]`, _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(offset_v, `${field_path}.offset[1]`, _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(rotation_rad, `${field_path}.rotation`, _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895);
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(scale_u, `${field_path}.scale[0]`, _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895);
  if (_bind$4.$tag === 0) {
    const _Err = _bind$4;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(scale_v, `${field_path}.scale[1]`, _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rowsN3extS2895);
  if (_bind$5.$tag === 0) {
    const _Err = _bind$5;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const c = _M0FP39hoskinson9jenevelle12v5__material8det__cos(rotation_rad);
  const s = _M0FP39hoskinson9jenevelle12v5__material8det__sin(rotation_rad);
  const row0 = _M0MP39hoskinson9jenevelle12v5__material7Vec4F3213from__doubles(scale_u * c, scale_v * s, offset_u, 0);
  const row1 = _M0MP39hoskinson9jenevelle12v5__material7Vec4F3213from__doubles(-scale_u * s, scale_v * c, offset_v, 0);
  return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__material7Vec4F32RP39hoskinson9jenevelle12v5__material7Vec4F32ERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok({ _0: row0, _1: row1 });
}
function _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__binding(binding, ctx, field_path) {
  if (binding.texture_index < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, `${field_path}.index`, "Negative glTF texture ordinal", _M0DTPC16option6OptionGOsE4None__));
  }
  if (binding.texture_index >= ctx.texture_count) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(6, `${field_path}.index`, "Texture index exceeds available glTF texture resource count", _M0DTPC16option6OptionGOsE4None__));
  }
  if (binding.sampler_index < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, `${field_path}.sampler`, "Negative glTF sampler ordinal", _M0DTPC16option6OptionGOsE4None__));
  }
  if (binding.sampler_index >= ctx.sampler_count) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(7, `${field_path}.sampler`, "Sampler index exceeds available glTF sampler resource count", _M0DTPC16option6OptionGOsE4None__));
  }
  if (binding.base_texcoord < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, `${field_path}.texCoord`, "Negative base texCoord ordinal", _M0DTPC16option6OptionGOsE4None__));
  }
  const spec = _M0FP39hoskinson9jenevelle12v5__material19slot__channel__spec(binding.slot);
  const enc_flags = spec.base_encoding_flags;
  let effective_texcoord = binding.base_texcoord;
  let has_transform = false;
  let texcoord_overridden = false;
  let offset_u = 0;
  let offset_v = 0;
  let rotation_rad = 0;
  let scale_u = 1;
  let scale_v = 1;
  const _bind = binding.transform;
  if (_bind === undefined) {
  } else {
    const _Some = _bind;
    const _tr = _Some;
    has_transform = true;
    offset_u = _tr.offset_u;
    offset_v = _tr.offset_v;
    rotation_rad = _tr.rotation_rad;
    scale_u = _tr.scale_u;
    scale_v = _tr.scale_v;
    const _bind$2 = _tr.texcoord_override;
    if (_bind$2 === undefined) {
    } else {
      const _Some$2 = _bind$2;
      const _ov = _Some$2;
      if (_ov < 0) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(5, `${field_path}.extensions.KHR_texture_transform.texCoord`, "Negative KHR_texture_transform.texCoord ordinal", _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__bindingN6constrS2921));
      }
      effective_texcoord = _ov;
      texcoord_overridden = true;
    }
  }
  if (effective_texcoord >= ctx.available_uv_set_count) {
    const tc_path = texcoord_overridden ? `${field_path}.extensions.KHR_texture_transform.texCoord` : `${field_path}.texCoord`;
    const ext_opt = texcoord_overridden ? _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__bindingN6constrS2922 : undefined;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(8, tc_path, "Selected effective UV set exceeds primitive available UV sets", ext_opt));
  }
  const transform_path = `${field_path}.extensions.KHR_texture_transform`;
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material38compute__khr__texture__transform__rows(offset_u, offset_v, rotation_rad, scale_u, scale_v, transform_path);
  let _bind$3;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    _bind$3 = _Ok._0;
  }
  const _row0 = _bind$3._0;
  const _row1 = _bind$3._1;
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material9UvBindingRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TP39hoskinson9jenevelle12v5__material9UvBinding(binding.slot, effective_texcoord, binding.texture_index, binding.sampler_index, enc_flags, _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(offset_u), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(offset_v), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(rotation_rad), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(scale_u), _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(scale_v), _row0, _row1, has_transform, texcoord_overridden, binding.sampler));
}
function _M0FP39hoskinson9jenevelle12v5__material25build__slot__index__table(indices) {
  if (0 >= indices.len) {
    $panic();
  }
  const _tmp = indices.buf[0];
  if (1 >= indices.len) {
    $panic();
  }
  const _tmp$2 = indices.buf[1];
  if (2 >= indices.len) {
    $panic();
  }
  const _tmp$3 = indices.buf[2];
  if (3 >= indices.len) {
    $panic();
  }
  const _tmp$4 = indices.buf[3];
  if (4 >= indices.len) {
    $panic();
  }
  const _tmp$5 = indices.buf[4];
  if (5 >= indices.len) {
    $panic();
  }
  const _tmp$6 = indices.buf[5];
  if (6 >= indices.len) {
    $panic();
  }
  const _tmp$7 = indices.buf[6];
  if (7 >= indices.len) {
    $panic();
  }
  const _tmp$8 = indices.buf[7];
  if (8 >= indices.len) {
    $panic();
  }
  const _tmp$9 = indices.buf[8];
  if (9 >= indices.len) {
    $panic();
  }
  const _tmp$10 = indices.buf[9];
  if (10 >= indices.len) {
    $panic();
  }
  const _tmp$11 = indices.buf[10];
  if (11 >= indices.len) {
    $panic();
  }
  const _tmp$12 = indices.buf[11];
  if (12 >= indices.len) {
    $panic();
  }
  const _tmp$13 = indices.buf[12];
  if (13 >= indices.len) {
    $panic();
  }
  return new _M0TP39hoskinson9jenevelle12v5__material14SlotIndexTable(_tmp, _tmp$2, _tmp$3, _tmp$4, _tmp$5, _tmp$6, _tmp$7, _tmp$8, _tmp$9, _tmp$10, _tmp$11, _tmp$12, _tmp$13, indices.buf[13], 0, 0);
}
function _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__material(input, ctx) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material30validate__required__extensions(input.extensions_required);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  if (input.material_index < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, "materials", "Negative glTF material index ordinal", _M0DTPC16option6OptionGOsE4None__));
  }
  if (ctx.texture_count < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, "textures", "Negative texture resource count", _M0DTPC16option6OptionGOsE4None__));
  }
  if (ctx.sampler_count < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, "samplers", "Negative sampler resource count", _M0DTPC16option6OptionGOsE4None__));
  }
  if (ctx.available_uv_set_count < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, "primitive.attributes", "Negative available UV set count", _M0DTPC16option6OptionGOsE4None__));
  }
  const prefix = `materials[${_M0MPC13int3Int18to__string_2einner(input.material_index, 10)}]`;
  if (input.malformed_known_extensions.len > 0) {
    const _bind$2 = input.malformed_known_extensions;
    if (0 >= _bind$2.len) {
      $panic();
    }
    const _bind$3 = _bind$2.buf[0];
    const _ext_name = _bind$3._0;
    const _detail = _bind$3._1;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(1, `${prefix}.extensions.${_ext_name}`, `Malformed known extension '${_ext_name}': ${_detail}`, _ext_name));
  }
  if (input.texture_slots.len > 14) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(9, `${prefix}.textures`, "Material exceeds maximum 14 UV table entries", _M0DTPC16option6OptionGOsE4None__));
  }
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__material9AlphaMode15from__gltf__str(input.alpha_mode_raw, `${prefix}.alphaMode`);
  let alpha_mode;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    alpha_mode = _Ok._0;
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.alpha_cutoff, 0, `${prefix}.alphaCutoff`, undefined);
  let alpha_cutoff;
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$3;
    const _v = _Ok._0;
    alpha_cutoff = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.base_color_r, 0, 1, `${prefix}.pbrMetallicRoughness.baseColorFactor[0]`, undefined);
  let bc_r;
  if (_bind$4.$tag === 0) {
    const _Err = _bind$4;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$4;
    bc_r = _Ok._0;
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.base_color_g, 0, 1, `${prefix}.pbrMetallicRoughness.baseColorFactor[1]`, undefined);
  let bc_g;
  if (_bind$5.$tag === 0) {
    const _Err = _bind$5;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$5;
    bc_g = _Ok._0;
  }
  const _bind$6 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.base_color_b, 0, 1, `${prefix}.pbrMetallicRoughness.baseColorFactor[2]`, undefined);
  let bc_b;
  if (_bind$6.$tag === 0) {
    const _Err = _bind$6;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$6;
    bc_b = _Ok._0;
  }
  const _bind$7 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.base_color_a, 0, 1, `${prefix}.pbrMetallicRoughness.baseColorFactor[3]`, undefined);
  let bc_a;
  if (_bind$7.$tag === 0) {
    const _Err = _bind$7;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$7;
    bc_a = _Ok._0;
  }
  const _bind$8 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.metallic_factor, 0, 1, `${prefix}.pbrMetallicRoughness.metallicFactor`, undefined);
  let metallic_factor;
  if (_bind$8.$tag === 0) {
    const _Err = _bind$8;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$8;
    const _v = _Ok._0;
    metallic_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$9 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.roughness_factor, 0, 1, `${prefix}.pbrMetallicRoughness.roughnessFactor`, undefined);
  let roughness_factor;
  if (_bind$9.$tag === 0) {
    const _Err = _bind$9;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$9;
    const _v = _Ok._0;
    roughness_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$10 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(input.normal_scale, `${prefix}.normalTexture.scale`, undefined);
  let normal_scale;
  if (_bind$10.$tag === 0) {
    const _Err = _bind$10;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$10;
    const _v = _Ok._0;
    normal_scale = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$11 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.occlusion_strength, 0, 1, `${prefix}.occlusionTexture.strength`, undefined);
  let occlusion_strength;
  if (_bind$11.$tag === 0) {
    const _Err = _bind$11;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$11;
    const _v = _Ok._0;
    occlusion_strength = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$12 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.emissive_r, 0, 1, `${prefix}.emissiveFactor[0]`, undefined);
  let em_r;
  if (_bind$12.$tag === 0) {
    const _Err = _bind$12;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$12;
    em_r = _Ok._0;
  }
  const _bind$13 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.emissive_g, 0, 1, `${prefix}.emissiveFactor[1]`, undefined);
  let em_g;
  if (_bind$13.$tag === 0) {
    const _Err = _bind$13;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$13;
    em_g = _Ok._0;
  }
  const _bind$14 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.emissive_b, 0, 1, `${prefix}.emissiveFactor[2]`, undefined);
  let em_b;
  if (_bind$14.$tag === 0) {
    const _Err = _bind$14;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$14;
    em_b = _Ok._0;
  }
  const _bind$15 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.emissive_strength, 0, `${prefix}.extensions.KHR_materials_emissive_strength.emissiveStrength`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2953);
  let emissive_strength;
  if (_bind$15.$tag === 0) {
    const _Err = _bind$15;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$15;
    const _v = _Ok._0;
    emissive_strength = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$16 = _M0FP39hoskinson9jenevelle12v5__material25dielectric__f0__from__ior(input.ior, `${prefix}.extensions.KHR_materials_ior.ior`);
  if (_bind$16.$tag === 0) {
    const _Err = _bind$16;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  }
  const ior_f32 = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(input.ior);
  const _bind$17 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.clearcoat_factor, 0, 1, `${prefix}.extensions.KHR_materials_clearcoat.clearcoatFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2954);
  let clearcoat_factor;
  if (_bind$17.$tag === 0) {
    const _Err = _bind$17;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$17;
    const _v = _Ok._0;
    clearcoat_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$18 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.clearcoat_roughness, 0, 1, `${prefix}.extensions.KHR_materials_clearcoat.clearcoatRoughnessFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2955);
  let clearcoat_roughness;
  if (_bind$18.$tag === 0) {
    const _Err = _bind$18;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$18;
    const _v = _Ok._0;
    clearcoat_roughness = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$19 = _M0FP39hoskinson9jenevelle12v5__material13check__finite(input.clearcoat_normal_scale, `${prefix}.extensions.KHR_materials_clearcoat.clearcoatNormalTexture.scale`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2956);
  let clearcoat_normal_scale;
  if (_bind$19.$tag === 0) {
    const _Err = _bind$19;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$19;
    const _v = _Ok._0;
    clearcoat_normal_scale = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$20 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.transmission_factor, 0, 1, `${prefix}.extensions.KHR_materials_transmission.transmissionFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2957);
  let transmission_factor;
  if (_bind$20.$tag === 0) {
    const _Err = _bind$20;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$20;
    const _v = _Ok._0;
    transmission_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$21 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.thickness_factor, 0, `${prefix}.extensions.KHR_materials_volume.thicknessFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2958);
  let thickness_factor;
  if (_bind$21.$tag === 0) {
    const _Err = _bind$21;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$21;
    const _v = _Ok._0;
    thickness_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$22 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.attenuation_color_r, 0, 1, `${prefix}.extensions.KHR_materials_volume.attenuationColor[0]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2959);
  let att_r;
  if (_bind$22.$tag === 0) {
    const _Err = _bind$22;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$22;
    att_r = _Ok._0;
  }
  const _bind$23 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.attenuation_color_g, 0, 1, `${prefix}.extensions.KHR_materials_volume.attenuationColor[1]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2960);
  let att_g;
  if (_bind$23.$tag === 0) {
    const _Err = _bind$23;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$23;
    att_g = _Ok._0;
  }
  const _bind$24 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.attenuation_color_b, 0, 1, `${prefix}.extensions.KHR_materials_volume.attenuationColor[2]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2961);
  let att_b;
  if (_bind$24.$tag === 0) {
    const _Err = _bind$24;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$24;
    att_b = _Ok._0;
  }
  const _bind$25 = input.attenuation_distance;
  let attenuation_distance;
  if (_bind$25.$tag === 0) {
    attenuation_distance = _M0DTPC16option6OptionGfE4None__;
  } else {
    const _Some = _bind$25;
    const _d = _Some._0;
    const _bind$26 = _M0FP39hoskinson9jenevelle12v5__material21check__min__exclusive(_d, 0, `${prefix}.extensions.KHR_materials_volume.attenuationDistance`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2962);
    if (_bind$26.$tag === 0) {
      const _Err = _bind$26;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$26;
      const _v = _Ok._0;
      attenuation_distance = new _M0DTPC16option6OptionGfE4Some(_M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v));
    }
  }
  const _bind$26 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.specular_factor, 0, 1, `${prefix}.extensions.KHR_materials_specular.specularFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2963);
  let specular_factor;
  if (_bind$26.$tag === 0) {
    const _Err = _bind$26;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$26;
    const _v = _Ok._0;
    specular_factor = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const _bind$27 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.specular_color_r, 0, `${prefix}.extensions.KHR_materials_specular.specularColorFactor[0]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2964);
  let spec_r;
  if (_bind$27.$tag === 0) {
    const _Err = _bind$27;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$27;
    spec_r = _Ok._0;
  }
  const _bind$28 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.specular_color_g, 0, `${prefix}.extensions.KHR_materials_specular.specularColorFactor[1]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2965);
  let spec_g;
  if (_bind$28.$tag === 0) {
    const _Err = _bind$28;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$28;
    spec_g = _Ok._0;
  }
  const _bind$29 = _M0FP39hoskinson9jenevelle12v5__material21check__min__inclusive(input.specular_color_b, 0, `${prefix}.extensions.KHR_materials_specular.specularColorFactor[2]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2966);
  let spec_b;
  if (_bind$29.$tag === 0) {
    const _Err = _bind$29;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$29;
    spec_b = _Ok._0;
  }
  const _bind$30 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.sheen_color_r, 0, 1, `${prefix}.extensions.KHR_materials_sheen.sheenColorFactor[0]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2967);
  let sheen_r;
  if (_bind$30.$tag === 0) {
    const _Err = _bind$30;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$30;
    sheen_r = _Ok._0;
  }
  const _bind$31 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.sheen_color_g, 0, 1, `${prefix}.extensions.KHR_materials_sheen.sheenColorFactor[1]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2968);
  let sheen_g;
  if (_bind$31.$tag === 0) {
    const _Err = _bind$31;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$31;
    sheen_g = _Ok._0;
  }
  const _bind$32 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.sheen_color_b, 0, 1, `${prefix}.extensions.KHR_materials_sheen.sheenColorFactor[2]`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2969);
  let sheen_b;
  if (_bind$32.$tag === 0) {
    const _Err = _bind$32;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$32;
    sheen_b = _Ok._0;
  }
  const _bind$33 = _M0FP39hoskinson9jenevelle12v5__material20check__range__closed(input.sheen_roughness, 0, 1, `${prefix}.extensions.KHR_materials_sheen.sheenRoughnessFactor`, _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__materialN6constrS2970);
  let sheen_roughness;
  if (_bind$33.$tag === 0) {
    const _Err = _bind$33;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$33;
    const _v = _Ok._0;
    sheen_roughness = _M0FP39hoskinson9jenevelle12v5__material26double__to__canonical__f32(_v);
  }
  const slot_map = _M0MPC15array5Array4makeGORP39hoskinson9jenevelle12v5__material9UvBindingE(14, undefined);
  let ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags4noneN6recordS2761;
  if (input.has_emissive_strength_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 128);
  }
  if (input.has_ior_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 16);
  }
  if (input.has_clearcoat_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 2);
  }
  if (input.has_transmission_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 4);
  }
  if (input.has_volume_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 8);
  }
  if (input.has_specular_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 32);
  }
  if (input.has_sheen_ext) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 64);
  }
  if (input.is_unlit) {
    ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 256);
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < input.texture_slots.len) {
      const _bind$34 = input.texture_slots;
      if (i < 0 || i >= _bind$34.len) {
        $panic();
      }
      const raw_slot = _bind$34.buf[i];
      const spec = _M0FP39hoskinson9jenevelle12v5__material19slot__channel__spec(raw_slot.slot);
      const slot_ord = _M0MP39hoskinson9jenevelle12v5__material11TextureSlot5index(raw_slot.slot);
      const slot_path = `${prefix}.${spec.gltf_field}`;
      if (slot_ord < 0 || slot_ord >= slot_map.len) {
        $panic();
      }
      const _bind$35 = slot_map.buf[slot_ord];
      if (_bind$35 === undefined) {
      } else {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(10, slot_path, `Duplicate texture binding for slot ${_M0MP39hoskinson9jenevelle12v5__material11TextureSlot7as__str(raw_slot.slot)}`, spec.extension_name));
      }
      const _bind$36 = _M0FP39hoskinson9jenevelle12v5__material33validate__and__build__uv__binding(raw_slot, ctx, slot_path);
      let built;
      if (_bind$36.$tag === 0) {
        const _Err = _bind$36;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$36;
        built = _Ok._0;
      }
      const _bind$37 = built;
      if (slot_ord < 0 || slot_ord >= slot_map.len) {
        $panic();
      }
      slot_map.buf[slot_ord] = _bind$37;
      if (built.has_transform) {
        ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, 1);
      }
      const _bind$38 = spec.extension_name;
      if (_bind$38 === undefined) {
      } else {
        const _Some = _bind$38;
        const _ext_n = _Some;
        const _bind$39 = _M0FP39hoskinson9jenevelle12v5__material26extension__flag__for__name(_ext_n);
        if (_bind$39 === undefined) {
        } else {
          const _Some$2 = _bind$39;
          const _bit = _Some$2;
          ext_flags = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10with__flag(ext_flags, _bit);
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const canonical_indices = _M0MPC15array5Array4makeGjE(14, -1);
  const uv_bindings = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material9UvBindingE([], 0);
  let presence_flags = 0;
  let _tmp$2 = 0;
  while (true) {
    const ord = _tmp$2;
    if (ord < 14) {
      if (ord < 0 || ord >= slot_map.len) {
        $panic();
      }
      const _bind$34 = slot_map.buf[ord];
      if (_bind$34 === undefined) {
      } else {
        const _Some = _bind$34;
        const _binding = _Some;
        const local_idx = uv_bindings.len;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(uv_bindings, _binding);
        if (ord < 0 || ord >= canonical_indices.len) {
          $panic();
        }
        canonical_indices.buf[ord] = local_idx;
        presence_flags = presence_flags | _M0MP39hoskinson9jenevelle12v5__material11TextureSlot13presence__bit(_binding.slot);
      }
      _tmp$2 = ord + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (attenuation_distance.$tag === 0) {
    presence_flags = presence_flags | 16384;
  }
  if (ctx.has_valid_gltf_tangents) {
    presence_flags = presence_flags | 32768;
  }
  const degradation_notes = _M0FP39hoskinson9jenevelle12v5__material30classify__optional__extensions(input.optional_extensions, prefix);
  const _bind$34 = _M0MP39hoskinson9jenevelle12v5__material11TextureSlot5index(2);
  if (_bind$34 < 0 || _bind$34 >= slot_map.len) {
    $panic();
  }
  const _bind$35 = _M0FP39hoskinson9jenevelle12v5__material23select__tangent__source(slot_map.buf[_bind$34], ctx.has_valid_gltf_tangents, ctx.normal_uv_degenerate, `${prefix}.normalTexture`);
  const _tangent_source = _bind$35._0;
  const _tangent_note = _bind$35._1;
  if (_tangent_note === undefined) {
  } else {
    const _Some = _tangent_note;
    const _n = _Some;
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(degradation_notes, _n);
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TP39hoskinson9jenevelle12v5__material10MaterialIR(input.name, _M0MP39hoskinson9jenevelle12v5__material7Vec4F3213from__doubles(bc_r, bc_g, bc_b, bc_a), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(em_r, em_g, em_b), emissive_strength, metallic_factor, roughness_factor, normal_scale, occlusion_strength, alpha_mode, alpha_cutoff, input.double_sided, ior_f32, clearcoat_factor, clearcoat_roughness, clearcoat_normal_scale, transmission_factor, thickness_factor, _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(att_r, att_g, att_b), attenuation_distance, specular_factor, _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(spec_r, spec_g, spec_b), _M0MP39hoskinson9jenevelle12v5__material7Vec3F3213from__doubles(sheen_r, sheen_g, sheen_b), sheen_roughness, ext_flags, presence_flags, input.uv_table_base, _M0FP39hoskinson9jenevelle12v5__material25build__slot__index__table(canonical_indices), uv_bindings, _tangent_source, degradation_notes));
}
function _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(val, field_path, extension_name, is_known_ext_root) {
  if (val.$tag === 6) {
    const _Object = val;
    const _m = _Object._0;
    return new _M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_m);
  } else {
    return new _M0DTPB6ResultGRPB3MapGsRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(is_known_ext_root ? 1 : 11, field_path, "Expected JSON object", extension_name));
  }
}
function _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(val, field_path, extension_name) {
  if (val.$tag === 5) {
    const _Array = val;
    const _a = _Array._0;
    return new _M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_a);
  } else {
    return new _M0DTPB6ResultGRPB5ArrayGRPC14json4JsonERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(11, field_path, "Expected JSON array", extension_name));
  }
}
function _M0FP39hoskinson9jenevelle12v5__material20json__expect__string(val, field_path, extension_name) {
  if (val.$tag === 4) {
    const _String = val;
    const _s = _String._0;
    return new _M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_s);
  } else {
    return new _M0DTPB6ResultGsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(11, field_path, "Expected JSON string", extension_name));
  }
}
function _M0FP39hoskinson9jenevelle12v5__material18json__expect__bool(val, field_path, extension_name) {
  switch (val.$tag) {
    case 1: {
      return _M0FP39hoskinson9jenevelle12v5__material18json__expect__boolN6constrS3211;
    }
    case 2: {
      return _M0FP39hoskinson9jenevelle12v5__material18json__expect__boolN6constrS3212;
    }
    default: {
      return new _M0DTPB6ResultGbRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(11, field_path, "Expected JSON boolean", extension_name));
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(val, field_path, extension_name) {
  if (val.$tag === 3) {
    const _Number = val;
    const _n = _Number._0;
    return _M0FP39hoskinson9jenevelle12v5__material18is__finite__double(_n) ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_n) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(2, field_path, "Expected finite JSON number", extension_name));
  } else {
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(11, field_path, "Expected JSON number", extension_name));
  }
}
function _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(val, field_path, extension_name, kind_on_bad_int) {
  if (val.$tag === 3) {
    const _Number = val;
    const _n = _Number._0;
    if (!_M0FP39hoskinson9jenevelle12v5__material18is__finite__double(_n)) {
      return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(2, field_path, "Expected finite integer", extension_name));
    }
    if (_M0MPC16double6Double5trunc(_n) !== _n || (_n < -2147483648 || _n > 2147483647)) {
      return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(kind_on_bad_int, field_path, "Expected exact 32-bit integer ordinal", extension_name));
    }
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_M0MPC16double6Double7to__int(_n));
  } else {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(11, field_path, "Expected JSON integer", extension_name));
  }
}
function _M0FP39hoskinson9jenevelle12v5__material19json__expect__int32(val, field_path, extension_name, kind_on_bad_int$46$opt) {
  let kind_on_bad_int;
  if (kind_on_bad_int$46$opt === undefined) {
    kind_on_bad_int = 5;
  } else {
    const _Some = kind_on_bad_int$46$opt;
    kind_on_bad_int = _Some;
  }
  return _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(val, field_path, extension_name, kind_on_bad_int);
}
function _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec2(val, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(val, field_path, extension_name);
  let arr;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    arr = _Ok._0;
  }
  if (arr.len !== 2) {
    return new _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(14, field_path, "Expected 2-component numeric vector", extension_name));
  }
  if (0 >= arr.len) {
    $panic();
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[0], `${field_path}[0]`, extension_name);
  let v0;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    v0 = _Ok._0;
  }
  if (1 >= arr.len) {
    $panic();
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[1], `${field_path}[1]`, extension_name);
  let v1;
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$3;
    v1 = _Ok._0;
  }
  return new _M0DTPB6ResultGUddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok({ _0: v0, _1: v1 });
}
function _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec3(val, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(val, field_path, extension_name);
  let arr;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    arr = _Ok._0;
  }
  if (arr.len !== 3) {
    return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(14, field_path, "Expected 3-component numeric vector", extension_name));
  }
  if (0 >= arr.len) {
    $panic();
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[0], `${field_path}[0]`, extension_name);
  let v0;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    v0 = _Ok._0;
  }
  if (1 >= arr.len) {
    $panic();
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[1], `${field_path}[1]`, extension_name);
  let v1;
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$3;
    v1 = _Ok._0;
  }
  if (2 >= arr.len) {
    $panic();
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[2], `${field_path}[2]`, extension_name);
  let v2;
  if (_bind$4.$tag === 0) {
    const _Err = _bind$4;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$4;
    v2 = _Ok._0;
  }
  return new _M0DTPB6ResultGUdddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok({ _0: v0, _1: v1, _2: v2 });
}
function _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec4(val, field_path, extension_name) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(val, field_path, extension_name);
  let arr;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    arr = _Ok._0;
  }
  if (arr.len !== 4) {
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(14, field_path, "Expected 4-component numeric vector", extension_name));
  }
  if (0 >= arr.len) {
    $panic();
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[0], `${field_path}[0]`, extension_name);
  let v0;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    v0 = _Ok._0;
  }
  if (1 >= arr.len) {
    $panic();
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[1], `${field_path}[1]`, extension_name);
  let v1;
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$3;
    v1 = _Ok._0;
  }
  if (2 >= arr.len) {
    $panic();
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[2], `${field_path}[2]`, extension_name);
  let v2;
  if (_bind$4.$tag === 0) {
    const _Err = _bind$4;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$4;
    v2 = _Ok._0;
  }
  if (3 >= arr.len) {
    $panic();
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(arr.buf[3], `${field_path}[3]`, extension_name);
  let v3;
  if (_bind$5.$tag === 0) {
    const _Err = _bind$5;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$5;
    v3 = _Ok._0;
  }
  return new _M0DTPB6ResultGUddddERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok({ _0: v0, _1: v1, _2: v2, _3: v3 });
}
function _M0FP39hoskinson9jenevelle12v5__material31is__extra__supported__extension(name, extras) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < extras.len) {
      if (i < 0 || i >= extras.len) {
        $panic();
      }
      if (extras.buf[i] === name) {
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
function _M0FP39hoskinson9jenevelle12v5__material15parse__samplers(root) {
  const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "samplers");
  if (_bind === undefined) {
    return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorE([], 0));
  } else {
    const _Some = _bind;
    const _samplers_val = _Some;
    const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(_samplers_val, "samplers", undefined);
    let arr;
    if (_bind$2.$tag === 0) {
      const _Err = _bind$2;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$2;
      arr = _Ok._0;
    }
    const out = _M0MPC15array5Array13Array_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(arr.len);
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < arr.len) {
        const p = `samplers[${_M0MPC13int3Int18to__string_2einner(i, 10)}]`;
        if (i < 0 || i >= arr.len) {
          $panic();
        }
        const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(arr.buf[i], p, undefined, false);
        let obj;
        if (_bind$3.$tag === 0) {
          const _Err = _bind$3;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
        } else {
          const _Ok = _bind$3;
          obj = _Ok._0;
        }
        const _bind$4 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "wrapS");
        let wrap_s;
        if (_bind$4 === undefined) {
          wrap_s = 2;
        } else {
          const _Some$2 = _bind$4;
          const _v = _Some$2;
          const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(_v, `${p}.wrapS`, undefined, 4);
          let code;
          if (_bind$5.$tag === 0) {
            const _Err = _bind$5;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$5;
            code = _Ok._0;
          }
          const _bind$6 = _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__code(code, `${p}.wrapS`);
          if (_bind$6.$tag === 0) {
            const _Err = _bind$6;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$6;
            wrap_s = _Ok._0;
          }
        }
        const _bind$5 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "wrapT");
        let wrap_t;
        if (_bind$5 === undefined) {
          wrap_t = 2;
        } else {
          const _Some$2 = _bind$5;
          const _v = _Some$2;
          const _bind$6 = _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(_v, `${p}.wrapT`, undefined, 4);
          let code;
          if (_bind$6.$tag === 0) {
            const _Err = _bind$6;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$6;
            code = _Ok._0;
          }
          const _bind$7 = _M0MP39hoskinson9jenevelle12v5__material15SamplerWrapMode16from__gltf__code(code, `${p}.wrapT`);
          if (_bind$7.$tag === 0) {
            const _Err = _bind$7;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$7;
            wrap_t = _Ok._0;
          }
        }
        const _bind$6 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "magFilter");
        let mag_filter;
        if (_bind$6 === undefined) {
          mag_filter = 1;
        } else {
          const _Some$2 = _bind$6;
          const _v = _Some$2;
          const _bind$7 = _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(_v, `${p}.magFilter`, undefined, 4);
          let code;
          if (_bind$7.$tag === 0) {
            const _Err = _bind$7;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$7;
            code = _Ok._0;
          }
          const _bind$8 = _M0MP39hoskinson9jenevelle12v5__material16SamplerMagFilter16from__gltf__code(code, `${p}.magFilter`);
          if (_bind$8.$tag === 0) {
            const _Err = _bind$8;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$8;
            mag_filter = _Ok._0;
          }
        }
        const _bind$7 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "minFilter");
        let min_filter;
        if (_bind$7 === undefined) {
          min_filter = 5;
        } else {
          const _Some$2 = _bind$7;
          const _v = _Some$2;
          const _bind$8 = _M0FP39hoskinson9jenevelle12v5__material27json__expect__int32_2einner(_v, `${p}.minFilter`, undefined, 4);
          let code;
          if (_bind$8.$tag === 0) {
            const _Err = _bind$8;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$8;
            code = _Ok._0;
          }
          const _bind$9 = _M0MP39hoskinson9jenevelle12v5__material16SamplerMinFilter16from__gltf__code(code, `${p}.minFilter`);
          if (_bind$9.$tag === 0) {
            const _Err = _bind$9;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$9;
            min_filter = _Ok._0;
          }
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(out, new _M0TP39hoskinson9jenevelle12v5__material17SamplerDescriptor(wrap_s, wrap_t, mag_filter, min_filter));
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material17SamplerDescriptorERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(out);
  }
}
function _M0FP39hoskinson9jenevelle12v5__material15parse__textures(root, samplers) {
  const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "textures");
  if (_bind === undefined) {
    return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefE([], 0));
  } else {
    const _Some = _bind;
    const _tex_val = _Some;
    const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(_tex_val, "textures", undefined);
    let arr;
    if (_bind$2.$tag === 0) {
      const _Err = _bind$2;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$2;
      arr = _Ok._0;
    }
    const out = _M0MPC15array5Array13Array_2einnerGRP39hoskinson9jenevelle12v5__material9UvBindingE(arr.len);
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < arr.len) {
        const p = `textures[${_M0MPC13int3Int18to__string_2einner(i, 10)}]`;
        if (i < 0 || i >= arr.len) {
          $panic();
        }
        const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(arr.buf[i], p, undefined, false);
        let obj;
        if (_bind$3.$tag === 0) {
          const _Err = _bind$3;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
        } else {
          const _Ok = _bind$3;
          obj = _Ok._0;
        }
        let sampler_index;
        let sampler;
        _L: {
          const _bind$4 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "sampler");
          if (_bind$4 === undefined) {
            sampler_index = 0;
            sampler = _M0MP39hoskinson9jenevelle12v5__material17SamplerDescriptor13default__gltfN6recordS2760;
            break _L;
          } else {
            const _Some$2 = _bind$4;
            const _sv = _Some$2;
            const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__int32(_sv, `${p}.sampler`, undefined, undefined);
            let si;
            if (_bind$5.$tag === 0) {
              const _Err = _bind$5;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$5;
              si = _Ok._0;
            }
            if (si < 0) {
              return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, `${p}.sampler`, "Negative sampler index on texture", _M0DTPC16option6OptionGOsE4None__));
            }
            if (si >= samplers.len) {
              return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(7, `${p}.sampler`, "Texture sampler index exceeds declared samplers array", _M0DTPC16option6OptionGOsE4None__));
            }
            if (si < 0 || si >= samplers.len) {
              $panic();
            }
            sampler_index = si;
            sampler = samplers.buf[si];
            break _L;
          }
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(out, new _M0TP39hoskinson9jenevelle12v5__material16ParsedTextureRef(sampler_index, sampler));
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle12v5__material16ParsedTextureRefERP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(out);
  }
}
function _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transform(tr_val, field_path) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(tr_val, field_path, _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406, true);
  let obj;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    obj = _Ok._0;
  }
  const _bind$2 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "offset");
  let _bind$3;
  if (_bind$2 === undefined) {
    _bind$3 = _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN5tupleS3407;
  } else {
    const _Some = _bind$2;
    const _v = _Some;
    const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec2(_v, `${field_path}.offset`, _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406);
    if (_bind$4.$tag === 0) {
      const _Err = _bind$4;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$4;
      _bind$3 = _Ok._0;
    }
  }
  const _offset_u = _bind$3._0;
  const _offset_v = _bind$3._1;
  const _bind$4 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "rotation");
  let rotation_rad;
  if (_bind$4 === undefined) {
    rotation_rad = 0;
  } else {
    const _Some = _bind$4;
    const _v = _Some;
    const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${field_path}.rotation`, _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406);
    if (_bind$5.$tag === 0) {
      const _Err = _bind$5;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$5;
      rotation_rad = _Ok._0;
    }
  }
  const _bind$5 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "scale");
  let _bind$6;
  if (_bind$5 === undefined) {
    _bind$6 = _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN5tupleS3408;
  } else {
    const _Some = _bind$5;
    const _v = _Some;
    const _bind$7 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec2(_v, `${field_path}.scale`, _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406);
    if (_bind$7.$tag === 0) {
      const _Err = _bind$7;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$7;
      _bind$6 = _Ok._0;
    }
  }
  const _scale_u = _bind$6._0;
  const _scale_v = _bind$6._1;
  const _bind$7 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "texCoord");
  let texcoord_override;
  if (_bind$7 === undefined) {
    texcoord_override = undefined;
  } else {
    const _Some = _bind$7;
    const _v = _Some;
    const _bind$8 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__int32(_v, `${field_path}.texCoord`, _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transformN3extS3406, undefined);
    if (_bind$8.$tag === 0) {
      const _Err = _bind$8;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$8;
      const _tc = _Ok._0;
      texcoord_override = _tc;
    }
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material17UvTransformParamsRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TP39hoskinson9jenevelle12v5__material17UvTransformParams(_offset_u, _offset_v, rotation_rad, _scale_u, _scale_v, texcoord_override));
}
function _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(slot, val, textures, field_path, extension_name, optional_extensions) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(val, field_path, extension_name, false);
  let obj;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    obj = _Ok._0;
  }
  const _bind$2 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "index");
  let tex_idx_val;
  if (_bind$2 === undefined) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(14, `${field_path}.index`, "Missing required textureInfo.index", extension_name));
  } else {
    const _Some = _bind$2;
    tex_idx_val = _Some;
  }
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__int32(tex_idx_val, `${field_path}.index`, extension_name, undefined);
  let tex_idx;
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$3;
    tex_idx = _Ok._0;
  }
  if (tex_idx < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(5, `${field_path}.index`, "Negative glTF texture ordinal", extension_name));
  }
  if (tex_idx >= textures.len) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(6, `${field_path}.index`, "Texture index exceeds declared glTF textures array", extension_name));
  }
  const _bind$4 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "texCoord");
  let base_texcoord;
  if (_bind$4 === undefined) {
    base_texcoord = 0;
  } else {
    const _Some = _bind$4;
    const _v = _Some;
    const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__int32(_v, `${field_path}.texCoord`, extension_name, undefined);
    if (_bind$5.$tag === 0) {
      const _Err = _bind$5;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$5;
      base_texcoord = _Ok._0;
    }
  }
  let transform = undefined;
  const _bind$5 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "extensions");
  if (_bind$5 === undefined) {
  } else {
    const _Some = _bind$5;
    const _exts_val = _Some;
    const _bind$6 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_exts_val, `${field_path}.extensions`, extension_name, false);
    let exts_obj;
    if (_bind$6.$tag === 0) {
      const _Err = _bind$6;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$6;
      exts_obj = _Ok._0;
    }
    const _it = _M0MPB3Map5iter2GsRPC14json4JsonE(exts_obj);
    while (true) {
      const _bind$7 = _M0MPB5Iter24nextGsRPC14json4JsonE(_it);
      if (_bind$7 === undefined) {
        break;
      } else {
        const _Some$2 = _bind$7;
        const _x = _Some$2;
        const _k = _x._0;
        const _v = _x._1;
        if (_k === "KHR_texture_transform") {
          const _bind$8 = _M0FP39hoskinson9jenevelle12v5__material25parse__texture__transform(_v, `${field_path}.extensions.KHR_texture_transform`);
          if (_bind$8.$tag === 0) {
            const _Err = _bind$8;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
          } else {
            const _Ok = _bind$8;
            const _tr = _Ok._0;
            transform = _tr;
          }
        } else {
          if (!_M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(_k)) {
            _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(optional_extensions, _k);
          }
        }
        continue;
      }
    }
  }
  if (tex_idx < 0 || tex_idx >= textures.len) {
    $panic();
  }
  const tref = textures.buf[tex_idx];
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TP39hoskinson9jenevelle12v5__material23TextureSlotBindingInput(slot, tex_idx, tref.sampler_index, base_texcoord, tref.sampler, transform));
}
function _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einner(root_json, material_index, available_uv_set_count, has_valid_gltf_tangents, normal_uv_degenerate, uv_table_base, extra_supported_document_extensions) {
  const _bind = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(root_json, "$", undefined, false);
  let root;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    root = _Ok._0;
  }
  const extensions_required = new _M0TPB5ArrayGsE([], 0);
  const _bind$2 = _M0MPB3Map3getGsRPC14json4JsonE(root, "extensionsRequired");
  if (_bind$2 === undefined) {
  } else {
    const _Some = _bind$2;
    const _req_val = _Some;
    const _bind$3 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(_req_val, "extensionsRequired", undefined);
    let req_arr;
    if (_bind$3.$tag === 0) {
      const _Err = _bind$3;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$3;
      req_arr = _Ok._0;
    }
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < req_arr.len) {
        const p = `extensionsRequired[${_M0MPC13int3Int18to__string_2einner(i, 10)}]`;
        if (i < 0 || i >= req_arr.len) {
          $panic();
        }
        const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__string(req_arr.buf[i], p, undefined);
        let name;
        if (_bind$4.$tag === 0) {
          const _Err = _bind$4;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
        } else {
          const _Ok = _bind$4;
          name = _Ok._0;
        }
        if (!_M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(name) && !_M0FP39hoskinson9jenevelle12v5__material31is__extra__supported__extension(name, extra_supported_document_extensions)) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal11new_2einner(0, p, `Unsupported required glTF material extension: ${name}`, name));
        }
        if (_M0FP39hoskinson9jenevelle12v5__material34is__supported__material__extension(name)) {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(extensions_required, name);
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  if (material_index < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, "materials", "Negative glTF material index ordinal", _M0DTPC16option6OptionGOsE4None__));
  }
  const _bind$3 = _M0MPB3Map3getGsRPC14json4JsonE(root, "materials");
  let materials_val;
  if (_bind$3 === undefined) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(14, "materials", "glTF document contains no materials array", _M0DTPC16option6OptionGOsE4None__));
  } else {
    const _Some = _bind$3;
    materials_val = _Some;
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle12v5__material19json__expect__array(materials_val, "materials", undefined);
  let materials_arr;
  if (_bind$4.$tag === 0) {
    const _Err = _bind$4;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$4;
    materials_arr = _Ok._0;
  }
  if (material_index >= materials_arr.len) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(5, `materials[${_M0MPC13int3Int18to__string_2einner(material_index, 10)}]`, "Material index out of bounds", _M0DTPC16option6OptionGOsE4None__));
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle12v5__material15parse__samplers(root);
  let samplers;
  if (_bind$5.$tag === 0) {
    const _Err = _bind$5;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$5;
    samplers = _Ok._0;
  }
  const _bind$6 = _M0FP39hoskinson9jenevelle12v5__material15parse__textures(root, samplers);
  let textures;
  if (_bind$6.$tag === 0) {
    const _Err = _bind$6;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$6;
    textures = _Ok._0;
  }
  const prefix = `materials[${_M0MPC13int3Int18to__string_2einner(material_index, 10)}]`;
  if (material_index < 0 || material_index >= materials_arr.len) {
    $panic();
  }
  const _bind$7 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(materials_arr.buf[material_index], prefix, undefined, false);
  let mat_obj;
  if (_bind$7.$tag === 0) {
    const _Err = _bind$7;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$7;
    mat_obj = _Ok._0;
  }
  const optional_extensions = new _M0TPB5ArrayGsE([], 0);
  const texture_slots = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__material23TextureSlotBindingInputE([], 0);
  let name = "";
  const _bind$8 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "name");
  if (_bind$8 === undefined) {
  } else {
    const _Some = _bind$8;
    const _v = _Some;
    const _bind$9 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__string(_v, `${prefix}.name`, undefined);
    if (_bind$9.$tag === 0) {
      const _Err = _bind$9;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$9;
      const _s = _Ok._0;
      name = _s;
    }
  }
  let alpha_mode_raw = "OPAQUE";
  const _bind$9 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "alphaMode");
  if (_bind$9 === undefined) {
  } else {
    const _Some = _bind$9;
    const _v = _Some;
    const _bind$10 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__string(_v, `${prefix}.alphaMode`, undefined);
    if (_bind$10.$tag === 0) {
      const _Err = _bind$10;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$10;
      const _s = _Ok._0;
      alpha_mode_raw = _s;
    }
  }
  let alpha_cutoff = 0.5;
  const _bind$10 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "alphaCutoff");
  if (_bind$10 === undefined) {
  } else {
    const _Some = _bind$10;
    const _v = _Some;
    const _bind$11 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${prefix}.alphaCutoff`, undefined);
    if (_bind$11.$tag === 0) {
      const _Err = _bind$11;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$11;
      const _x = _Ok._0;
      alpha_cutoff = _x;
    }
  }
  let double_sided = false;
  const _bind$11 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "doubleSided");
  if (_bind$11 === undefined) {
  } else {
    const _Some = _bind$11;
    const _v = _Some;
    const _bind$12 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__bool(_v, `${prefix}.doubleSided`, undefined);
    if (_bind$12.$tag === 0) {
      const _Err = _bind$12;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$12;
      const _b = _Ok._0;
      double_sided = _b;
    }
  }
  let base_color_r = 1;
  let base_color_g = 1;
  let base_color_b = 1;
  let base_color_a = 1;
  let metallic_factor = 1;
  let roughness_factor = 1;
  const _bind$12 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "pbrMetallicRoughness");
  if (_bind$12 === undefined) {
  } else {
    const _Some = _bind$12;
    const _pbr_val = _Some;
    const pbr_path = `${prefix}.pbrMetallicRoughness`;
    const _bind$13 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_pbr_val, pbr_path, undefined, false);
    let pbr_obj;
    if (_bind$13.$tag === 0) {
      const _Err = _bind$13;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$13;
      pbr_obj = _Ok._0;
    }
    const _bind$14 = _M0MPB3Map3getGsRPC14json4JsonE(pbr_obj, "baseColorFactor");
    if (_bind$14 === undefined) {
    } else {
      const _Some$2 = _bind$14;
      const _v = _Some$2;
      const _bind$15 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec4(_v, `${pbr_path}.baseColorFactor`, undefined);
      if (_bind$15.$tag === 0) {
        const _Err = _bind$15;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$15;
        const _x = _Ok._0;
        const _r = _x._0;
        const _g = _x._1;
        const _b = _x._2;
        const _a = _x._3;
        base_color_r = _r;
        base_color_g = _g;
        base_color_b = _b;
        base_color_a = _a;
      }
    }
    const _bind$15 = _M0MPB3Map3getGsRPC14json4JsonE(pbr_obj, "metallicFactor");
    if (_bind$15 === undefined) {
    } else {
      const _Some$2 = _bind$15;
      const _v = _Some$2;
      const _bind$16 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${pbr_path}.metallicFactor`, undefined);
      if (_bind$16.$tag === 0) {
        const _Err = _bind$16;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$16;
        const _x = _Ok._0;
        metallic_factor = _x;
      }
    }
    const _bind$16 = _M0MPB3Map3getGsRPC14json4JsonE(pbr_obj, "roughnessFactor");
    if (_bind$16 === undefined) {
    } else {
      const _Some$2 = _bind$16;
      const _v = _Some$2;
      const _bind$17 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${pbr_path}.roughnessFactor`, undefined);
      if (_bind$17.$tag === 0) {
        const _Err = _bind$17;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$17;
        const _x = _Ok._0;
        roughness_factor = _x;
      }
    }
    const _bind$17 = _M0MPB3Map3getGsRPC14json4JsonE(pbr_obj, "baseColorTexture");
    if (_bind$17 === undefined) {
    } else {
      const _Some$2 = _bind$17;
      const _v = _Some$2;
      const _bind$18 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(0, _v, textures, `${pbr_path}.baseColorTexture`, undefined, optional_extensions);
      if (_bind$18.$tag === 0) {
        const _Err = _bind$18;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$18;
        const _b = _Ok._0;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
      }
    }
    const _bind$18 = _M0MPB3Map3getGsRPC14json4JsonE(pbr_obj, "metallicRoughnessTexture");
    if (_bind$18 === undefined) {
    } else {
      const _Some$2 = _bind$18;
      const _v = _Some$2;
      const _bind$19 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(1, _v, textures, `${pbr_path}.metallicRoughnessTexture`, undefined, optional_extensions);
      if (_bind$19.$tag === 0) {
        const _Err = _bind$19;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$19;
        const _b = _Ok._0;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
      }
    }
  }
  let normal_scale = 1;
  const _bind$13 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "normalTexture");
  if (_bind$13 === undefined) {
  } else {
    const _Some = _bind$13;
    const _v = _Some;
    const np = `${prefix}.normalTexture`;
    const _bind$14 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_v, np, undefined, false);
    let nobj;
    if (_bind$14.$tag === 0) {
      const _Err = _bind$14;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$14;
      nobj = _Ok._0;
    }
    const _bind$15 = _M0MPB3Map3getGsRPC14json4JsonE(nobj, "scale");
    if (_bind$15 === undefined) {
    } else {
      const _Some$2 = _bind$15;
      const _sv = _Some$2;
      const _bind$16 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_sv, `${np}.scale`, undefined);
      if (_bind$16.$tag === 0) {
        const _Err = _bind$16;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$16;
        const _x = _Ok._0;
        normal_scale = _x;
      }
    }
    const _bind$16 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(2, _v, textures, np, undefined, optional_extensions);
    if (_bind$16.$tag === 0) {
      const _Err = _bind$16;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$16;
      const _b = _Ok._0;
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
    }
  }
  let occlusion_strength = 1;
  const _bind$14 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "occlusionTexture");
  if (_bind$14 === undefined) {
  } else {
    const _Some = _bind$14;
    const _v = _Some;
    const op = `${prefix}.occlusionTexture`;
    const _bind$15 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_v, op, undefined, false);
    let oobj;
    if (_bind$15.$tag === 0) {
      const _Err = _bind$15;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$15;
      oobj = _Ok._0;
    }
    const _bind$16 = _M0MPB3Map3getGsRPC14json4JsonE(oobj, "strength");
    if (_bind$16 === undefined) {
    } else {
      const _Some$2 = _bind$16;
      const _sv = _Some$2;
      const _bind$17 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_sv, `${op}.strength`, undefined);
      if (_bind$17.$tag === 0) {
        const _Err = _bind$17;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
      } else {
        const _Ok = _bind$17;
        const _x = _Ok._0;
        occlusion_strength = _x;
      }
    }
    const _bind$17 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(3, _v, textures, op, undefined, optional_extensions);
    if (_bind$17.$tag === 0) {
      const _Err = _bind$17;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$17;
      const _b = _Ok._0;
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
    }
  }
  let emissive_r = 0;
  let emissive_g = 0;
  let emissive_b = 0;
  const _bind$15 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "emissiveFactor");
  if (_bind$15 === undefined) {
  } else {
    const _Some = _bind$15;
    const _v = _Some;
    const _bind$16 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec3(_v, `${prefix}.emissiveFactor`, undefined);
    if (_bind$16.$tag === 0) {
      const _Err = _bind$16;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$16;
      const _x = _Ok._0;
      const _r = _x._0;
      const _g = _x._1;
      const _b = _x._2;
      emissive_r = _r;
      emissive_g = _g;
      emissive_b = _b;
    }
  }
  const _bind$16 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "emissiveTexture");
  if (_bind$16 === undefined) {
  } else {
    const _Some = _bind$16;
    const _v = _Some;
    const _bind$17 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(4, _v, textures, `${prefix}.emissiveTexture`, undefined, optional_extensions);
    if (_bind$17.$tag === 0) {
      const _Err = _bind$17;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$17;
      const _b = _Ok._0;
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
    }
  }
  let emissive_strength = 1;
  let has_emissive_strength_ext = false;
  let ior = 1.5;
  let has_ior_ext = false;
  let clearcoat_factor = 0;
  let clearcoat_roughness = 0;
  let clearcoat_normal_scale = 1;
  let has_clearcoat_ext = false;
  let transmission_factor = 0;
  let has_transmission_ext = false;
  let thickness_factor = 0;
  let attenuation_color_r = 1;
  let attenuation_color_g = 1;
  let attenuation_color_b = 1;
  let attenuation_distance = _M0DTPC16option6OptionGdE4None__;
  let has_volume_ext = false;
  let specular_factor = 1;
  let specular_color_r = 1;
  let specular_color_g = 1;
  let specular_color_b = 1;
  let has_specular_ext = false;
  let sheen_color_r = 0;
  let sheen_color_g = 0;
  let sheen_color_b = 0;
  let sheen_roughness = 0;
  let has_sheen_ext = false;
  let is_unlit = false;
  const _bind$17 = _M0MPB3Map3getGsRPC14json4JsonE(mat_obj, "extensions");
  if (_bind$17 === undefined) {
  } else {
    const _Some = _bind$17;
    const _exts_val = _Some;
    const _bind$18 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_exts_val, `${prefix}.extensions`, undefined, false);
    let exts_obj;
    if (_bind$18.$tag === 0) {
      const _Err = _bind$18;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
    } else {
      const _Ok = _bind$18;
      exts_obj = _Ok._0;
    }
    const _it = _M0MPB3Map5iter2GsRPC14json4JsonE(exts_obj);
    while (true) {
      const _bind$19 = _M0MPB5Iter24nextGsRPC14json4JsonE(_it);
      if (_bind$19 === undefined) {
        break;
      } else {
        const _Some$2 = _bind$19;
        const _x = _Some$2;
        const _ext_key = _x._0;
        const _ext_val = _x._1;
        const ep = `${prefix}.extensions.${_ext_key}`;
        switch (_ext_key) {
          case "KHR_materials_clearcoat": {
            has_clearcoat_ext = true;
            const _bind$20 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502, true);
            let obj;
            if (_bind$20.$tag === 0) {
              const _Err = _bind$20;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$20;
              obj = _Ok._0;
            }
            const _bind$21 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "clearcoatFactor");
            if (_bind$21 === undefined) {
            } else {
              const _Some$3 = _bind$21;
              const _v = _Some$3;
              const _bind$22 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.clearcoatFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502);
              if (_bind$22.$tag === 0) {
                const _Err = _bind$22;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$22;
                const _x$2 = _Ok._0;
                clearcoat_factor = _x$2;
              }
            }
            const _bind$22 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "clearcoatRoughnessFactor");
            if (_bind$22 === undefined) {
            } else {
              const _Some$3 = _bind$22;
              const _v = _Some$3;
              const _bind$23 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.clearcoatRoughnessFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502);
              if (_bind$23.$tag === 0) {
                const _Err = _bind$23;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$23;
                const _x$2 = _Ok._0;
                clearcoat_roughness = _x$2;
              }
            }
            const _bind$23 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "clearcoatTexture");
            if (_bind$23 === undefined) {
            } else {
              const _Some$3 = _bind$23;
              const _v = _Some$3;
              const _bind$24 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(5, _v, textures, `${ep}.clearcoatTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502, optional_extensions);
              if (_bind$24.$tag === 0) {
                const _Err = _bind$24;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$24;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            const _bind$24 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "clearcoatRoughnessTexture");
            if (_bind$24 === undefined) {
            } else {
              const _Some$3 = _bind$24;
              const _v = _Some$3;
              const _bind$25 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(6, _v, textures, `${ep}.clearcoatRoughnessTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502, optional_extensions);
              if (_bind$25.$tag === 0) {
                const _Err = _bind$25;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$25;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            const _bind$25 = _M0MPB3Map3getGsRPC14json4JsonE(obj, "clearcoatNormalTexture");
            if (_bind$25 === undefined) {
            } else {
              const _Some$3 = _bind$25;
              const _v = _Some$3;
              const cnp = `${ep}.clearcoatNormalTexture`;
              const _bind$26 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_v, cnp, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502, false);
              let cn_obj;
              if (_bind$26.$tag === 0) {
                const _Err = _bind$26;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$26;
                cn_obj = _Ok._0;
              }
              const _bind$27 = _M0MPB3Map3getGsRPC14json4JsonE(cn_obj, "scale");
              if (_bind$27 === undefined) {
              } else {
                const _Some$4 = _bind$27;
                const _sv = _Some$4;
                const _bind$28 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_sv, `${cnp}.scale`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502);
                if (_bind$28.$tag === 0) {
                  const _Err = _bind$28;
                  const _e = _Err._0;
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
                } else {
                  const _Ok = _bind$28;
                  const _x$2 = _Ok._0;
                  clearcoat_normal_scale = _x$2;
                }
              }
              const _bind$28 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(7, _v, textures, cnp, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3502, optional_extensions);
              if (_bind$28.$tag === 0) {
                const _Err = _bind$28;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$28;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            break;
          }
          case "KHR_materials_transmission": {
            has_transmission_ext = true;
            const _bind$26 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3503, true);
            let obj$2;
            if (_bind$26.$tag === 0) {
              const _Err = _bind$26;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$26;
              obj$2 = _Ok._0;
            }
            const _bind$27 = _M0MPB3Map3getGsRPC14json4JsonE(obj$2, "transmissionFactor");
            if (_bind$27 === undefined) {
            } else {
              const _Some$3 = _bind$27;
              const _v = _Some$3;
              const _bind$28 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.transmissionFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3503);
              if (_bind$28.$tag === 0) {
                const _Err = _bind$28;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$28;
                const _x$2 = _Ok._0;
                transmission_factor = _x$2;
              }
            }
            const _bind$28 = _M0MPB3Map3getGsRPC14json4JsonE(obj$2, "transmissionTexture");
            if (_bind$28 === undefined) {
            } else {
              const _Some$3 = _bind$28;
              const _v = _Some$3;
              const _bind$29 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(8, _v, textures, `${ep}.transmissionTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3503, optional_extensions);
              if (_bind$29.$tag === 0) {
                const _Err = _bind$29;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$29;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            break;
          }
          case "KHR_materials_volume": {
            has_volume_ext = true;
            const _bind$29 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504, true);
            let obj$3;
            if (_bind$29.$tag === 0) {
              const _Err = _bind$29;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$29;
              obj$3 = _Ok._0;
            }
            const _bind$30 = _M0MPB3Map3getGsRPC14json4JsonE(obj$3, "thicknessFactor");
            if (_bind$30 === undefined) {
            } else {
              const _Some$3 = _bind$30;
              const _v = _Some$3;
              const _bind$31 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.thicknessFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504);
              if (_bind$31.$tag === 0) {
                const _Err = _bind$31;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$31;
                const _x$2 = _Ok._0;
                thickness_factor = _x$2;
              }
            }
            const _bind$31 = _M0MPB3Map3getGsRPC14json4JsonE(obj$3, "thicknessTexture");
            if (_bind$31 === undefined) {
            } else {
              const _Some$3 = _bind$31;
              const _v = _Some$3;
              const _bind$32 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(9, _v, textures, `${ep}.thicknessTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504, optional_extensions);
              if (_bind$32.$tag === 0) {
                const _Err = _bind$32;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$32;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            const _bind$32 = _M0MPB3Map3getGsRPC14json4JsonE(obj$3, "attenuationDistance");
            if (_bind$32 === undefined) {
            } else {
              const _Some$3 = _bind$32;
              const _v = _Some$3;
              const _bind$33 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.attenuationDistance`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504);
              if (_bind$33.$tag === 0) {
                const _Err = _bind$33;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$33;
                const _x$2 = _Ok._0;
                attenuation_distance = new _M0DTPC16option6OptionGdE4Some(_x$2);
              }
            }
            const _bind$33 = _M0MPB3Map3getGsRPC14json4JsonE(obj$3, "attenuationColor");
            if (_bind$33 === undefined) {
            } else {
              const _Some$3 = _bind$33;
              const _v = _Some$3;
              const _bind$34 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec3(_v, `${ep}.attenuationColor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3504);
              if (_bind$34.$tag === 0) {
                const _Err = _bind$34;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$34;
                const _x$2 = _Ok._0;
                const _r = _x$2._0;
                const _g = _x$2._1;
                const _b = _x$2._2;
                attenuation_color_r = _r;
                attenuation_color_g = _g;
                attenuation_color_b = _b;
              }
            }
            break;
          }
          case "KHR_materials_ior": {
            has_ior_ext = true;
            const _bind$34 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3505, true);
            let obj$4;
            if (_bind$34.$tag === 0) {
              const _Err = _bind$34;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$34;
              obj$4 = _Ok._0;
            }
            const _bind$35 = _M0MPB3Map3getGsRPC14json4JsonE(obj$4, "ior");
            if (_bind$35 === undefined) {
            } else {
              const _Some$3 = _bind$35;
              const _v = _Some$3;
              const _bind$36 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.ior`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3505);
              if (_bind$36.$tag === 0) {
                const _Err = _bind$36;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$36;
                const _x$2 = _Ok._0;
                ior = _x$2;
              }
            }
            break;
          }
          case "KHR_materials_specular": {
            has_specular_ext = true;
            const _bind$36 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506, true);
            let obj$5;
            if (_bind$36.$tag === 0) {
              const _Err = _bind$36;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$36;
              obj$5 = _Ok._0;
            }
            const _bind$37 = _M0MPB3Map3getGsRPC14json4JsonE(obj$5, "specularFactor");
            if (_bind$37 === undefined) {
            } else {
              const _Some$3 = _bind$37;
              const _v = _Some$3;
              const _bind$38 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.specularFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506);
              if (_bind$38.$tag === 0) {
                const _Err = _bind$38;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$38;
                const _x$2 = _Ok._0;
                specular_factor = _x$2;
              }
            }
            const _bind$38 = _M0MPB3Map3getGsRPC14json4JsonE(obj$5, "specularTexture");
            if (_bind$38 === undefined) {
            } else {
              const _Some$3 = _bind$38;
              const _v = _Some$3;
              const _bind$39 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(10, _v, textures, `${ep}.specularTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506, optional_extensions);
              if (_bind$39.$tag === 0) {
                const _Err = _bind$39;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$39;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            const _bind$39 = _M0MPB3Map3getGsRPC14json4JsonE(obj$5, "specularColorFactor");
            if (_bind$39 === undefined) {
            } else {
              const _Some$3 = _bind$39;
              const _v = _Some$3;
              const _bind$40 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec3(_v, `${ep}.specularColorFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506);
              if (_bind$40.$tag === 0) {
                const _Err = _bind$40;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$40;
                const _x$2 = _Ok._0;
                const _r = _x$2._0;
                const _g = _x$2._1;
                const _b = _x$2._2;
                specular_color_r = _r;
                specular_color_g = _g;
                specular_color_b = _b;
              }
            }
            const _bind$40 = _M0MPB3Map3getGsRPC14json4JsonE(obj$5, "specularColorTexture");
            if (_bind$40 === undefined) {
            } else {
              const _Some$3 = _bind$40;
              const _v = _Some$3;
              const _bind$41 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(11, _v, textures, `${ep}.specularColorTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3506, optional_extensions);
              if (_bind$41.$tag === 0) {
                const _Err = _bind$41;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$41;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            break;
          }
          case "KHR_materials_sheen": {
            has_sheen_ext = true;
            const _bind$41 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507, true);
            let obj$6;
            if (_bind$41.$tag === 0) {
              const _Err = _bind$41;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$41;
              obj$6 = _Ok._0;
            }
            const _bind$42 = _M0MPB3Map3getGsRPC14json4JsonE(obj$6, "sheenColorFactor");
            if (_bind$42 === undefined) {
            } else {
              const _Some$3 = _bind$42;
              const _v = _Some$3;
              const _bind$43 = _M0FP39hoskinson9jenevelle12v5__material18json__expect__vec3(_v, `${ep}.sheenColorFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507);
              if (_bind$43.$tag === 0) {
                const _Err = _bind$43;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$43;
                const _x$2 = _Ok._0;
                const _r = _x$2._0;
                const _g = _x$2._1;
                const _b = _x$2._2;
                sheen_color_r = _r;
                sheen_color_g = _g;
                sheen_color_b = _b;
              }
            }
            const _bind$43 = _M0MPB3Map3getGsRPC14json4JsonE(obj$6, "sheenColorTexture");
            if (_bind$43 === undefined) {
            } else {
              const _Some$3 = _bind$43;
              const _v = _Some$3;
              const _bind$44 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(12, _v, textures, `${ep}.sheenColorTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507, optional_extensions);
              if (_bind$44.$tag === 0) {
                const _Err = _bind$44;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$44;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            const _bind$44 = _M0MPB3Map3getGsRPC14json4JsonE(obj$6, "sheenRoughnessFactor");
            if (_bind$44 === undefined) {
            } else {
              const _Some$3 = _bind$44;
              const _v = _Some$3;
              const _bind$45 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.sheenRoughnessFactor`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507);
              if (_bind$45.$tag === 0) {
                const _Err = _bind$45;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$45;
                const _x$2 = _Ok._0;
                sheen_roughness = _x$2;
              }
            }
            const _bind$45 = _M0MPB3Map3getGsRPC14json4JsonE(obj$6, "sheenRoughnessTexture");
            if (_bind$45 === undefined) {
            } else {
              const _Some$3 = _bind$45;
              const _v = _Some$3;
              const _bind$46 = _M0FP39hoskinson9jenevelle12v5__material20parse__texture__info(13, _v, textures, `${ep}.sheenRoughnessTexture`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3507, optional_extensions);
              if (_bind$46.$tag === 0) {
                const _Err = _bind$46;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$46;
                const _b = _Ok._0;
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(texture_slots, _b);
              }
            }
            break;
          }
          case "KHR_materials_emissive_strength": {
            has_emissive_strength_ext = true;
            const _bind$46 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3508, true);
            let obj$7;
            if (_bind$46.$tag === 0) {
              const _Err = _bind$46;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            } else {
              const _Ok = _bind$46;
              obj$7 = _Ok._0;
            }
            const _bind$47 = _M0MPB3Map3getGsRPC14json4JsonE(obj$7, "emissiveStrength");
            if (_bind$47 === undefined) {
            } else {
              const _Some$3 = _bind$47;
              const _v = _Some$3;
              const _bind$48 = _M0FP39hoskinson9jenevelle12v5__material20json__expect__number(_v, `${ep}.emissiveStrength`, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3508);
              if (_bind$48.$tag === 0) {
                const _Err = _bind$48;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
              } else {
                const _Ok = _bind$48;
                const _x$2 = _Ok._0;
                emissive_strength = _x$2;
              }
            }
            break;
          }
          case "KHR_materials_unlit": {
            is_unlit = true;
            const _bind$48 = _M0FP39hoskinson9jenevelle12v5__material28json__expect__object_2einner(_ext_val, ep, _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einnerN8ext__optS3509, true);
            if (_bind$48.$tag === 0) {
              const _Err = _bind$48;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
            }
            break;
          }
          default: {
            _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(optional_extensions, _ext_key);
          }
        }
        continue;
      }
    }
  }
  const sampler_count_eff = samplers.len > 0 ? samplers.len : 1;
  const ctx = new _M0TP39hoskinson9jenevelle12v5__material23MaterialResourceContext(textures.len, sampler_count_eff, available_uv_set_count, has_valid_gltf_tangents, normal_uv_degenerate);
  const desc = new _M0TP39hoskinson9jenevelle12v5__material23MaterialDescriptorInput(material_index, name, extensions_required, optional_extensions, new _M0TPB5ArrayGUssEE([], 0), base_color_r, base_color_g, base_color_b, base_color_a, emissive_r, emissive_g, emissive_b, emissive_strength, has_emissive_strength_ext, metallic_factor, roughness_factor, normal_scale, occlusion_strength, alpha_mode_raw, alpha_cutoff, double_sided, ior, has_ior_ext, clearcoat_factor, clearcoat_roughness, clearcoat_normal_scale, has_clearcoat_ext, transmission_factor, has_transmission_ext, thickness_factor, attenuation_color_r, attenuation_color_g, attenuation_color_b, attenuation_distance, has_volume_ext, specular_factor, specular_color_r, specular_color_g, specular_color_b, has_specular_ext, sheen_color_r, sheen_color_g, sheen_color_b, sheen_roughness, has_sheen_ext, is_unlit, uv_table_base, texture_slots);
  return _M0FP39hoskinson9jenevelle12v5__material30validate__and__build__material(desc, ctx);
}
function _M0FP39hoskinson9jenevelle12v5__material36decode__gltf__material__json_2einner(doc_json, material_index, available_uv_set_count, has_valid_gltf_tangents, normal_uv_degenerate, uv_table_base, extra_supported_document_extensions) {
  let parsed;
  let _try_err;
  _L: {
    _L$2: {
      const _bind = _M0FPC14json13parse_2einner(new _M0TPC16string10StringView(doc_json, 0, doc_json.length), 128, true, false);
      if (_bind.$tag === 1) {
        const _ok = _bind;
        parsed = _ok._0;
      } else {
        const _err = _bind;
        _try_err = _err._0;
        break _L$2;
      }
      break _L;
    }
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material10MaterialIRRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(14, "$", "glTF material JSON failed strict parse (syntax error or duplicate key)", _M0DTPC16option6OptionGOsE4None__));
  }
  return _M0FP39hoskinson9jenevelle12v5__material43decode__gltf__material__from__value_2einner(parsed, material_index, available_uv_set_count, has_valid_gltf_tangents, normal_uv_degenerate, uv_table_base, extra_supported_document_extensions);
}
function _M0FP39hoskinson9jenevelle12v5__material28decode__gltf__material__json(doc_json, material_index, available_uv_set_count$46$opt, has_valid_gltf_tangents$46$opt, normal_uv_degenerate$46$opt, uv_table_base$46$opt, extra_supported_document_extensions$46$opt) {
  let available_uv_set_count;
  if (available_uv_set_count$46$opt === undefined) {
    available_uv_set_count = 1;
  } else {
    const _Some = available_uv_set_count$46$opt;
    available_uv_set_count = _Some;
  }
  const has_valid_gltf_tangents = has_valid_gltf_tangents$46$opt === -1 ? false : has_valid_gltf_tangents$46$opt;
  const normal_uv_degenerate = normal_uv_degenerate$46$opt === -1 ? false : normal_uv_degenerate$46$opt;
  let uv_table_base;
  if (uv_table_base$46$opt === undefined) {
    uv_table_base = 0;
  } else {
    const _Some = uv_table_base$46$opt;
    uv_table_base = _Some;
  }
  let extra_supported_document_extensions;
  if (extra_supported_document_extensions$46$opt === undefined) {
    extra_supported_document_extensions = new _M0TPB5ArrayGsE([], 0);
  } else {
    const _Some = extra_supported_document_extensions$46$opt;
    extra_supported_document_extensions = _Some;
  }
  return _M0FP39hoskinson9jenevelle12v5__material36decode__gltf__material__json_2einner(doc_json, material_index, available_uv_set_count, has_valid_gltf_tangents, normal_uv_degenerate, uv_table_base, extra_supported_document_extensions);
}
function _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(dst, off, v) {
  const _p = v & 255;
  if (off >>> 0 < dst.length) {
    dst[off] = _p & 255;
  } else {
    $oob();
  }
  const _tmp = off + 1 | 0;
  const _p$2 = v >>> 8 & 255;
  if (_tmp >>> 0 < dst.length) {
    dst[_tmp] = _p$2 & 255;
  } else {
    $oob();
  }
  const _tmp$2 = off + 2 | 0;
  const _p$3 = v >>> 16 & 255;
  if (_tmp$2 >>> 0 < dst.length) {
    dst[_tmp$2] = _p$3 & 255;
  } else {
    $oob();
  }
  const _tmp$3 = off + 3 | 0;
  const _p$4 = v >>> 24 & 255;
  if (_tmp$3 >>> 0 < dst.length) {
    dst[_tmp$3] = _p$4 & 255;
  } else {
    $oob();
  }
}
function _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(dst, off, v) {
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(dst, off, $i32_reinterpret_f32(v === Math.fround(0) ? Math.fround(0) : v));
}
function _M0FP39hoskinson9jenevelle12v5__material13read__u32__le(src, off) {
  const b0 = off >>> 0 < src.length ? src[off] : $oob();
  const _tmp = off + 1 | 0;
  const b1 = _tmp >>> 0 < src.length ? src[_tmp] : $oob();
  const _tmp$2 = off + 2 | 0;
  const b2 = _tmp$2 >>> 0 < src.length ? src[_tmp$2] : $oob();
  const _tmp$3 = off + 3 | 0;
  const b3 = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
  return b0 | b1 << 8 | b2 << 16 | b3 << 24;
}
function _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hex(data) {
  const sb = _M0MPB13StringBuilder21StringBuilder_2einner(Math.imul(data.length, 2) | 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < data.length) {
      const b = i >>> 0 < data.length ? data[i] : $oob();
      const _tmp$2 = b >> 4 & 15;
      _M0IPB13StringBuilderPB6Logger11write__char(sb, _tmp$2 >>> 0 < _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hexN3hexS4043.length ? _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hexN3hexS4043.charCodeAt(_tmp$2) : $oob());
      const _tmp$3 = b & 15;
      _M0IPB13StringBuilderPB6Logger11write__char(sb, _tmp$3 >>> 0 < _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hexN3hexS4043.length ? _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hexN3hexS4043.charCodeAt(_tmp$3) : $oob());
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return sb.val;
}
function _M0FP39hoskinson9jenevelle12v5__material18sha256__bytes__hex(data) {
  const k = [1116352408, 1899447441, -1245643825, -373957723, 961987163, 1508970993, -1841331548, -1424204075, -670586216, 310598401, 607225278, 1426881987, 1925078388, -2132889090, -1680079193, -1046744716, -459576895, -272742522, 264347078, 604807628, 770255983, 1249150122, 1555081692, 1996064986, -1740746414, -1473132947, -1341970488, -1084653625, -958395405, -710438585, 113926993, 338241895, 666307205, 773529912, 1294757372, 1396182291, 1695183700, 1986661051, -2117940946, -1838011259, -1564481375, -1474664885, -1035236496, -949202525, -778901479, -694614492, -200395387, 275423344, 430227734, 506948616, 659060556, 883997877, 958139571, 1322822218, 1537002063, 1747873779, 1955562222, 2024104815, -2067236844, -1933114872, -1866530822, -1538233109, -1090935817, -965641998];
  let h0 = 1779033703;
  let h1 = -1150833019;
  let h2 = 1013904242;
  let h3 = -1521486534;
  let h4 = 1359893119;
  let h5 = -1694144372;
  let h6 = 528734635;
  let h7 = 1541459225;
  const msg_len = data.length;
  const bit_len = BigInt.asUintN(64, BigInt.asUintN(64, BigInt(msg_len)) * 8n);
  const rem = (msg_len + 9 | 0) % 64 | 0;
  const pad_zeros = rem === 0 ? 0 : 64 - rem | 0;
  const total_len = ((msg_len + 1 | 0) + pad_zeros | 0) + 8 | 0;
  const padded = $makebytes(total_len, 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < msg_len) {
      if (i >>> 0 < padded.length) {
        padded[i] = i >>> 0 < data.length ? data[i] : $oob();
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (msg_len >>> 0 < padded.length) {
    padded[msg_len] = 128;
  } else {
    $oob();
  }
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 8) {
      const shift = Math.imul(7 - i | 0, 8) | 0;
      const _tmp$3 = (total_len - 8 | 0) + i | 0;
      if (_tmp$3 >>> 0 < padded.length) {
        padded[_tmp$3] = Number(BigInt.asUintN(8, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asIntN(64, bit_len) >> BigInt(shift & 63)) & 255n)));
      } else {
        $oob();
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const w = $make_array_len_and_init(64, 0);
  const block_count = total_len / 64 | 0;
  let _tmp$3 = 0;
  while (true) {
    const blk = _tmp$3;
    if (blk < block_count) {
      const boff = Math.imul(blk, 64) | 0;
      let _tmp$4 = 0;
      while (true) {
        const i = _tmp$4;
        if (i < 16) {
          const o = boff + (Math.imul(i, 4) | 0) | 0;
          const b0 = o >>> 0 < padded.length ? padded[o] : $oob();
          const _tmp$5 = o + 1 | 0;
          const b1 = _tmp$5 >>> 0 < padded.length ? padded[_tmp$5] : $oob();
          const _tmp$6 = o + 2 | 0;
          const b2 = _tmp$6 >>> 0 < padded.length ? padded[_tmp$6] : $oob();
          const _tmp$7 = o + 3 | 0;
          const b3 = _tmp$7 >>> 0 < padded.length ? padded[_tmp$7] : $oob();
          if (i >>> 0 < w.length) {
            w[i] = b0 << 24 | b1 << 16 | b2 << 8 | b3;
          } else {
            $oob();
          }
          _tmp$4 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      let _tmp$5 = 16;
      while (true) {
        const i = _tmp$5;
        if (i < 64) {
          const _tmp$6 = i - 15 | 0;
          const _p = _tmp$6 >>> 0 < w.length ? w[_tmp$6] : $oob();
          const _tmp$7 = _p >>> 7 | _p << 25;
          const _tmp$8 = i - 15 | 0;
          const _p$2 = _tmp$8 >>> 0 < w.length ? w[_tmp$8] : $oob();
          const _tmp$9 = _tmp$7 ^ (_p$2 >>> 18 | _p$2 << 14);
          const _tmp$10 = i - 15 | 0;
          const s0 = _tmp$9 ^ ((_tmp$10 >>> 0 < w.length ? w[_tmp$10] : $oob()) >>> 3 | 0);
          const _tmp$11 = i - 2 | 0;
          const _p$3 = _tmp$11 >>> 0 < w.length ? w[_tmp$11] : $oob();
          const _tmp$12 = _p$3 >>> 17 | _p$3 << 15;
          const _tmp$13 = i - 2 | 0;
          const _p$4 = _tmp$13 >>> 0 < w.length ? w[_tmp$13] : $oob();
          const _tmp$14 = _tmp$12 ^ (_p$4 >>> 19 | _p$4 << 13);
          const _tmp$15 = i - 2 | 0;
          const s1 = _tmp$14 ^ ((_tmp$15 >>> 0 < w.length ? w[_tmp$15] : $oob()) >>> 10 | 0);
          const _tmp$16 = i - 16 | 0;
          const _tmp$17 = ((_tmp$16 >>> 0 < w.length ? w[_tmp$16] : $oob()) >>> 0) + (s0 >>> 0) | 0;
          const _tmp$18 = i - 7 | 0;
          if (i >>> 0 < w.length) {
            w[i] = (((_tmp$17 >>> 0) + ((_tmp$18 >>> 0 < w.length ? w[_tmp$18] : $oob()) >>> 0) | 0) >>> 0) + (s1 >>> 0) | 0;
          } else {
            $oob();
          }
          _tmp$5 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      let a = h0;
      let b = h1;
      let c = h2;
      let d = h3;
      let e = h4;
      let f = h5;
      let g = h6;
      let h = h7;
      let _tmp$6 = 0;
      while (true) {
        const i = _tmp$6;
        if (i < 64) {
          const _p = e;
          const _tmp$7 = _p >>> 6 | _p << 26;
          const _p$2 = e;
          const _tmp$8 = _tmp$7 ^ (_p$2 >>> 11 | _p$2 << 21);
          const _p$3 = e;
          const s1 = _tmp$8 ^ (_p$3 >>> 25 | _p$3 << 7);
          const ch = e & f ^ ~e & g;
          const temp1 = (((((((h >>> 0) + (s1 >>> 0) | 0) >>> 0) + (ch >>> 0) | 0) >>> 0) + ((i >>> 0 < k.length ? k[i] : $oob()) >>> 0) | 0) >>> 0) + ((i >>> 0 < w.length ? w[i] : $oob()) >>> 0) | 0;
          const _p$4 = a;
          const _tmp$9 = _p$4 >>> 2 | _p$4 << 30;
          const _p$5 = a;
          const _tmp$10 = _tmp$9 ^ (_p$5 >>> 13 | _p$5 << 19);
          const _p$6 = a;
          const s0 = _tmp$10 ^ (_p$6 >>> 22 | _p$6 << 10);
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
          _tmp$6 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      h0 = (h0 >>> 0) + (a >>> 0) | 0;
      h1 = (h1 >>> 0) + (b >>> 0) | 0;
      h2 = (h2 >>> 0) + (c >>> 0) | 0;
      h3 = (h3 >>> 0) + (d >>> 0) | 0;
      h4 = (h4 >>> 0) + (e >>> 0) | 0;
      h5 = (h5 >>> 0) + (f >>> 0) | 0;
      h6 = (h6 >>> 0) + (g >>> 0) | 0;
      h7 = (h7 >>> 0) + (h >>> 0) | 0;
      _tmp$3 = blk + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const digest = $makebytes(32, 0);
  let hs_buf = [h0, h1, h2, h3, h4, h5, h6, h7];
  let hs_len = 8;
  let _tmp$4 = 0;
  while (true) {
    const i = _tmp$4;
    if (i < 8) {
      if (i < 0 || i >= hs_len) {
        $panic();
      }
      const v = hs_buf[i];
      const _tmp$5 = Math.imul(i, 4) | 0;
      const _p = v >>> 24 & 255;
      if (_tmp$5 >>> 0 < digest.length) {
        digest[_tmp$5] = _p & 255;
      } else {
        $oob();
      }
      const _tmp$6 = (Math.imul(i, 4) | 0) + 1 | 0;
      const _p$2 = v >>> 16 & 255;
      if (_tmp$6 >>> 0 < digest.length) {
        digest[_tmp$6] = _p$2 & 255;
      } else {
        $oob();
      }
      const _tmp$7 = (Math.imul(i, 4) | 0) + 2 | 0;
      const _p$3 = v >>> 8 & 255;
      if (_tmp$7 >>> 0 < digest.length) {
        digest[_tmp$7] = _p$3 & 255;
      } else {
        $oob();
      }
      const _tmp$8 = (Math.imul(i, 4) | 0) + 3 | 0;
      const _p$4 = v & 255;
      if (_tmp$8 >>> 0 < digest.length) {
        digest[_tmp$8] = _p$4 & 255;
      } else {
        $oob();
      }
      _tmp$4 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FP39hoskinson9jenevelle12v5__material14bytes__to__hex(_M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(digest, 0, digest.length)));
}
function _M0FP39hoskinson9jenevelle12v5__material17sha256__utf8__hex(s) {
  return _M0FP39hoskinson9jenevelle12v5__material18sha256__bytes__hex(_M0FPC28encoding4utf814encode_2einner(new _M0TPC16string10StringView(s, 0, s.length), false));
}
function _M0FP39hoskinson9jenevelle12v5__material36compute__abi__feature__flags_2einner(ir, opts) {
  let flags = _M0MP39hoskinson9jenevelle12v5__material10MaterialIR19feature__flags__u32(ir);
  if (opts.pack_ao_in_mr_r) {
    flags = flags | 512;
  }
  if (opts.pack_sheen_rough_in_color_a) {
    flags = flags | 1024;
  }
  if (opts.pack_specular_factor_in_color_a) {
    flags = flags | 2048;
  }
  const is_foreground = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags17has__transmission(ir.extension_flags) || _M0IP39hoskinson9jenevelle12v5__material9AlphaModePB2Eq5equal(ir.alpha_mode, 2);
  if (opts.enable_ssao_receiver && (!_M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__unlit(ir.extension_flags) && !is_foreground)) {
    flags = flags | 4096;
  }
  return flags;
}
function _M0FP39hoskinson9jenevelle12v5__material38derive__material__variant__key_2einner(ir, opts) {
  const ext = ir.extension_flags;
  const is_unlit = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__unlit(ext);
  const uses_transmission = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags17has__transmission(ext);
  const uses_clearcoat = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags14has__clearcoat(ext);
  const uses_sheen = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags10has__sheen(ext);
  const uses_specular = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags13has__specular(ext);
  const uses_emissive_strength = _M0MP39hoskinson9jenevelle12v5__material14ExtensionFlags23has__emissive__strength(ext);
  const is_foreground = uses_transmission || _M0IP39hoskinson9jenevelle12v5__material9AlphaModePB2Eq5equal(ir.alpha_mode, 2);
  const uses_ssao = opts.enable_ssao_receiver && (!is_unlit && !is_foreground);
  const logical_count = ir.uv_bindings.len;
  let saved = 0;
  if (opts.pack_ao_in_mr_r && (_M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 1) && _M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 3))) {
    saved = saved + 1 | 0;
  }
  if (opts.pack_sheen_rough_in_color_a && (_M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 12) && _M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 13))) {
    saved = saved + 1 | 0;
  }
  if (opts.pack_specular_factor_in_color_a && (_M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 11) && _M0MP39hoskinson9jenevelle12v5__material10MaterialIR18has__texture__slot(ir, 10))) {
    saved = saved + 1 | 0;
  }
  const physical_count = logical_count - saved | 0;
  const variant_name = is_unlit ? "unlit" : uses_transmission && uses_specular ? "extended_mixed_specular_transmission_ibl_shadow" : uses_transmission ? "mixed_clearcoat_sheen_transmission_ibl_shadow" : uses_specular && (uses_clearcoat || uses_sheen) ? "extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao" : uses_clearcoat || uses_sheen ? (uses_ssao ? "clearcoat_sheen_ibl_shadow_ssao" : "clearcoat_sheen_ibl_shadow") : uses_ssao ? "core_mr_ibl_shadow_ssao" : "core_mr_ibl_shadow";
  const abi_feature_flags = _M0FP39hoskinson9jenevelle12v5__material36compute__abi__feature__flags_2einner(ir, opts);
  const presence_flags = ir.presence_flags;
  const canonical_key_string = `${variant_name}|alpha=${_M0MP39hoskinson9jenevelle12v5__material9AlphaMode13as__gltf__str(ir.alpha_mode)}|feat=0x${_M0MPC14uint4UInt18to__string_2einner(abi_feature_flags, 10)}|pres=0x${_M0MPC14uint4UInt18to__string_2einner(presence_flags, 10)}|phys=${_M0MPC13int3Int18to__string_2einner(physical_count, 10)}`;
  return new _M0TP39hoskinson9jenevelle12v5__material18MaterialVariantKey(variant_name, ir.alpha_mode, ir.double_sided, is_unlit, uses_transmission, uses_clearcoat, uses_sheen, uses_specular, uses_emissive_strength, uses_ssao, (ir.presence_flags & 32768) !== 0, opts.pack_ao_in_mr_r, opts.pack_sheen_rough_in_color_a, opts.pack_specular_factor_in_color_a, logical_count, physical_count, abi_feature_flags, presence_flags, canonical_key_string);
}
function _M0FP39hoskinson9jenevelle12v5__material42pack__material__ir__to__ubo__bytes_2einner(ir, opts) {
  const ubo = _M0MP39hoskinson9jenevelle12v5__material10MaterialIR11ubo__fields(ir);
  const feature_flags = _M0FP39hoskinson9jenevelle12v5__material36compute__abi__feature__flags_2einner(ir, opts);
  const buf = $makebytes(256, 0);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 0, ubo.row0_base_color.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 4, ubo.row0_base_color.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 8, ubo.row0_base_color.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 12, ubo.row0_base_color.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 16, ubo.row1_emissive_and_strength.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 20, ubo.row1_emissive_and_strength.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 24, ubo.row1_emissive_and_strength.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 28, ubo.row1_emissive_and_strength.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 32, ubo.row2_pbr_factors.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 36, ubo.row2_pbr_factors.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 40, ubo.row2_pbr_factors.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 44, ubo.row2_pbr_factors.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 48, ubo.row3_alpha_ior_trans_thick.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 52, ubo.row3_alpha_ior_trans_thick.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 56, ubo.row3_alpha_ior_trans_thick.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 60, ubo.row3_alpha_ior_trans_thick.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 64, ubo.row4_attenuation.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 68, ubo.row4_attenuation.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 72, ubo.row4_attenuation.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 76, ubo.row4_attenuation.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 80, ubo.row5_coat_and_specular.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 84, ubo.row5_coat_and_specular.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 88, ubo.row5_coat_and_specular.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 92, ubo.row5_coat_and_specular.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 96, ubo.row6_specular_color_sheen_rough.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 100, ubo.row6_specular_color_sheen_rough.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 104, ubo.row6_specular_color_sheen_rough.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 108, ubo.row6_specular_color_sheen_rough.w);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 112, ubo.row7_sheen_color_and_reserved.x);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 116, ubo.row7_sheen_color_and_reserved.y);
  _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, 120, ubo.row7_sheen_color_and_reserved.z);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 124, 0);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 128, feature_flags);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 132, ubo.row8_alpha_mode);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 136, ubo.row8_presence_flags);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 140, ubo.row8_uv_table_base);
  const s = ubo.slots;
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 144, s.base_color);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 148, s.metallic_roughness);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 152, s.normal);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 156, s.occlusion);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 160, s.emissive);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 164, s.clearcoat);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 168, s.clearcoat_roughness);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 172, s.clearcoat_normal);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 176, s.transmission);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 180, s.thickness);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 184, s.specular_factor);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 188, s.specular_color);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 192, s.sheen_color);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 196, s.sheen_roughness);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 200, 0);
  _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, 204, 0);
  const out = _M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(buf, 0, buf.length));
  let reserved_offs_buf = [124, 200, 204, 208, 212, 216, 220, 224, 228, 232, 236, 240, 244, 248, 252];
  let reserved_offs_len = 15;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < reserved_offs_len) {
      if (i < 0 || i >= reserved_offs_len) {
        $panic();
      }
      const off = reserved_offs_buf[i];
      if (_M0FP39hoskinson9jenevelle12v5__material13read__u32__le(out, off) !== 0) {
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(13, `ubo.offset[${_M0MPC13int3Int18to__string_2einner(off, 10)}]`, "Reserved material UBO word is non-zero", _M0DTPC16option6OptionGOsE4None__));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(out);
}
function _M0FP39hoskinson9jenevelle12v5__material37pack__uv__bindings__to__bytes_2einner(bindings, opts) {
  if (bindings.len > 14) {
    return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(9, "uv_table", "UV table exceeds maximum 14 entries (672 B)", _M0DTPC16option6OptionGOsE4None__));
  }
  const total_bytes = Math.imul(bindings.len, 48) | 0;
  const buf = $makebytes(total_bytes, 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < bindings.len) {
      if (i < 0 || i >= bindings.len) {
        $panic();
      }
      const b = bindings.buf[i];
      if ((b.encoding_flags & 128) !== 0) {
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(13, `uv_table[${_M0MPC13int3Int18to__string_2einner(i, 10)}].encoding_flags`, "Forbidden GL render-target V-flip bit set on material UV entry", _M0DTPC16option6OptionGOsE4None__));
      }
      if (b.affine_row0.w !== Math.fround(0) || b.affine_row1.w !== Math.fround(0)) {
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_M0MP39hoskinson9jenevelle12v5__material15MaterialRefusal3new(13, `uv_table[${_M0MPC13int3Int18to__string_2einner(i, 10)}].reserved`, "Non-zero reserved float in UV affine row", _M0DTPC16option6OptionGOsE4None__));
      }
      let enc = b.encoding_flags;
      if (opts.pack_ao_in_mr_r && (_M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 1) || _M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 3))) {
        enc = enc | 64;
      }
      if (opts.pack_sheen_rough_in_color_a && (_M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 12) || _M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 13))) {
        enc = enc | 64;
      }
      if (opts.pack_specular_factor_in_color_a && (_M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 11) || _M0IP39hoskinson9jenevelle12v5__material11TextureSlotPB2Eq5equal(b.slot, 10))) {
        enc = enc | 64;
      }
      const base = Math.imul(i, 48) | 0;
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base, b.affine_row0.x);
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base + 4 | 0, b.affine_row0.y);
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base + 8 | 0, b.affine_row0.z);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 12 | 0, 0);
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base + 16 | 0, b.affine_row1.x);
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base + 20 | 0, b.affine_row1.y);
      _M0FP39hoskinson9jenevelle12v5__material14write__f32__le(buf, base + 24 | 0, b.affine_row1.z);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 28 | 0, 0);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 32 | 0, b.uv_set);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 36 | 0, b.texture_index);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 40 | 0, b.sampler_index);
      _M0FP39hoskinson9jenevelle12v5__material14write__u32__le(buf, base + 44 | 0, enc);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(_M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(buf, 0, buf.length)));
}
function _M0FP39hoskinson9jenevelle12v5__material33compile__material__record_2einner(ir, opts) {
  const variant_key = _M0FP39hoskinson9jenevelle12v5__material38derive__material__variant__key_2einner(ir, opts);
  const _bind = _M0FP39hoskinson9jenevelle12v5__material42pack__material__ir__to__ubo__bytes_2einner(ir, opts);
  let ubo_bytes;
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind;
    ubo_bytes = _Ok._0;
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material37pack__uv__bindings__to__bytes_2einner(_M0MP39hoskinson9jenevelle12v5__material10MaterialIR22uv__bindings__snapshot(ir), opts);
  let uv_table_bytes;
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE3Err(_e);
  } else {
    const _Ok = _bind$2;
    uv_table_bytes = _Ok._0;
  }
  const ubo_sha256 = _M0FP39hoskinson9jenevelle12v5__material18sha256__bytes__hex(ubo_bytes);
  const uv_table_sha256 = _M0FP39hoskinson9jenevelle12v5__material18sha256__bytes__hex(uv_table_bytes);
  const material_digest_sha256 = _M0FP39hoskinson9jenevelle12v5__material17sha256__utf8__hex(`jenevelle-v5-mat-digest/1|3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146|${variant_key.canonical_key_string}|${ubo_sha256}|${uv_table_sha256}`);
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__material22CompiledMaterialRecordRP39hoskinson9jenevelle12v5__material15MaterialRefusalE2Ok(new _M0TP39hoskinson9jenevelle12v5__material22CompiledMaterialRecord(variant_key, ubo_bytes, uv_table_bytes, ubo_sha256, uv_table_sha256, material_digest_sha256));
}
function _M0IP39hoskinson9jenevelle10v5__postfx15HandleLifecyclePB2Eq5equal(_x_1422, _x_1423) {
  switch (_x_1422) {
    case 0: {
      if (_x_1423 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1423 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1423 === 2) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1423 === 3) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx11SdrAaMethodPB2Eq5equal(_x_1416, _x_1417) {
  switch (_x_1416) {
    case 0: {
      if (_x_1417 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1417 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1417 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(_x_1410, _x_1411) {
  switch (_x_1410) {
    case 0: {
      if (_x_1411 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1411 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1411 === 2) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1411 === 3) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_x_1390, _x_1391) {
  switch (_x_1390.$tag) {
    case 0: {
      if (_x_1391.$tag === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1391.$tag === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1391.$tag === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_1391.$tag === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_1391.$tag === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_1391.$tag === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_1391.$tag === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_1391.$tag === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      if (_x_1391.$tag === 8) {
        return true;
      } else {
        return false;
      }
    }
    case 9: {
      const _BloomDownsampleMip = _x_1390;
      const _$42$x0_1392 = _BloomDownsampleMip._0;
      if (_x_1391.$tag === 9) {
        const _BloomDownsampleMip$2 = _x_1391;
        const _$42$y0_1393 = _BloomDownsampleMip$2._0;
        return _$42$x0_1392 === _$42$y0_1393;
      } else {
        return false;
      }
    }
    case 10: {
      const _BloomUpsampleMip = _x_1390;
      const _$42$x0_1394 = _BloomUpsampleMip._0;
      if (_x_1391.$tag === 10) {
        const _BloomUpsampleMip$2 = _x_1391;
        const _$42$y0_1395 = _BloomUpsampleMip$2._0;
        return _$42$x0_1394 === _$42$y0_1395;
      } else {
        return false;
      }
    }
    case 11: {
      if (_x_1391.$tag === 11) {
        return true;
      } else {
        return false;
      }
    }
    case 12: {
      if (_x_1391.$tag === 12) {
        return true;
      } else {
        return false;
      }
    }
    case 13: {
      if (_x_1391.$tag === 13) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1391.$tag === 14) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx13RenderBackendPB2Eq5equal(_x_1314, _x_1315) {
  if (_x_1314 === 0) {
    if (_x_1315 === 0) {
      return true;
    } else {
      return false;
    }
  } else {
    if (_x_1315 === 1) {
      return true;
    } else {
      return false;
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(_x_1294, _x_1295) {
  switch (_x_1294.$tag) {
    case 0: {
      if (_x_1295.$tag === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1295.$tag === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1295.$tag === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_1295.$tag === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_1295.$tag === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_1295.$tag === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_1295.$tag === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_1295.$tag === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      const _LinearHdrBloomDownsample = _x_1294;
      const _$42$x0_1296 = _LinearHdrBloomDownsample._0;
      if (_x_1295.$tag === 8) {
        const _LinearHdrBloomDownsample$2 = _x_1295;
        const _$42$y0_1297 = _LinearHdrBloomDownsample$2._0;
        return _$42$x0_1296 === _$42$y0_1297;
      } else {
        return false;
      }
    }
    case 9: {
      const _LinearHdrBloomUpsample = _x_1294;
      const _$42$x0_1298 = _LinearHdrBloomUpsample._0;
      if (_x_1295.$tag === 9) {
        const _LinearHdrBloomUpsample$2 = _x_1295;
        const _$42$y0_1299 = _LinearHdrBloomUpsample$2._0;
        return _$42$x0_1298 === _$42$y0_1299;
      } else {
        return false;
      }
    }
    case 10: {
      if (_x_1295.$tag === 10) {
        return true;
      } else {
        return false;
      }
    }
    case 11: {
      if (_x_1295.$tag === 11) {
        return true;
      } else {
        return false;
      }
    }
    case 12: {
      if (_x_1295.$tag === 12) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1295.$tag === 13) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(_x_1272, _x_1273) {
  switch (_x_1272) {
    case 0: {
      if (_x_1273 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1273 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1273 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_1273 === 3) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1273 === 4) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(_x_1254, _x_1255) {
  switch (_x_1254) {
    case 0: {
      if (_x_1255 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1255 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1255 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_1255 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_1255 === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_1255 === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_1255 === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_1255 === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      if (_x_1255 === 8) {
        return true;
      } else {
        return false;
      }
    }
    case 9: {
      if (_x_1255 === 9) {
        return true;
      } else {
        return false;
      }
    }
    case 10: {
      if (_x_1255 === 10) {
        return true;
      } else {
        return false;
      }
    }
    case 11: {
      if (_x_1255 === 11) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1255 === 12) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx11ColorDomainPB2Eq5equal(_x_822, _x_823) {
  switch (_x_822) {
    case 0: {
      if (_x_823 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_823 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_823 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_823 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_823 === 4) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_823 === 5) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__postfx16OptionalPassKindPB2Eq5equal(_x_810, _x_811) {
  switch (_x_810) {
    case 0: {
      if (_x_811 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_811 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_811 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__postfx16AttachmentFormat17is__srgb__encoded(self) {
  switch (self) {
    case 4: {
      return true;
    }
    case 6: {
      return true;
    }
    case 7: {
      return true;
    }
    case 0: {
      return false;
    }
    case 1: {
      return false;
    }
    case 2: {
      return false;
    }
    case 3: {
      return false;
    }
    case 5: {
      return false;
    }
    case 8: {
      return false;
    }
    case 9: {
      return false;
    }
    case 10: {
      return false;
    }
    case 11: {
      return false;
    }
    default: {
      return false;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__postfx16AttachmentFormat29is__compatible__with__backend(self, backend) {
  if (backend === 0) {
    switch (self) {
      case 0: {
        return true;
      }
      case 2: {
        return true;
      }
      case 3: {
        return true;
      }
      case 4: {
        return true;
      }
      case 5: {
        return true;
      }
      case 6: {
        return true;
      }
      case 8: {
        return true;
      }
      case 9: {
        return true;
      }
      case 11: {
        return true;
      }
      case 12: {
        return true;
      }
      default: {
        return false;
      }
    }
  } else {
    switch (self) {
      case 1: {
        return true;
      }
      case 2: {
        return true;
      }
      case 3: {
        return true;
      }
      case 7: {
        return true;
      }
      case 10: {
        return true;
      }
      case 11: {
        return true;
      }
      case 12: {
        return true;
      }
      default: {
        return false;
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__postfx14ToneMapProfile20default__for_2einner(operator, exposure) {
  return new _M0TP39hoskinson9jenevelle10v5__postfx14ToneMapProfile(operator, exposure, 1, "linear-srgb-rec709", "fd2bd09ef84abb6c80d825066d193812aed1e1e4");
}
function _M0MP39hoskinson9jenevelle10v5__postfx14ToneMapProfile12default__for(operator, exposure$46$opt) {
  let exposure;
  if (exposure$46$opt.$tag === 1) {
    const _Some = exposure$46$opt;
    exposure = _Some._0;
  } else {
    exposure = 1;
  }
  return _M0MP39hoskinson9jenevelle10v5__postfx14ToneMapProfile20default__for_2einner(operator, exposure);
}
function _M0MP39hoskinson9jenevelle10v5__postfx21OutputEncodingProfile19for__target__format(target_format) {
  return _M0MP39hoskinson9jenevelle10v5__postfx16AttachmentFormat17is__srgb__encoded(target_format) ? new _M0TP39hoskinson9jenevelle10v5__postfx21OutputEncodingProfile(0, target_format, false, 1) : new _M0TP39hoskinson9jenevelle10v5__postfx21OutputEncodingProfile(1, target_format, true, 1);
}
function _M0MP39hoskinson9jenevelle10v5__postfx12BloomProfile28default__linear__hdr_2einner(enabled, threshold_linear, intensity, mip_levels) {
  return new _M0TP39hoskinson9jenevelle10v5__postfx12BloomProfile(enabled, threshold_linear, intensity, mip_levels, "horizontal_then_vertical", true, true);
}
function _M0MP39hoskinson9jenevelle10v5__postfx12PostPassKind25is__post__sampling__stage(self) {
  switch (self.$tag) {
    case 8: {
      return true;
    }
    case 9: {
      return true;
    }
    case 10: {
      return true;
    }
    case 11: {
      return true;
    }
    case 12: {
      return true;
    }
    case 13: {
      return true;
    }
    case 0: {
      return false;
    }
    case 1: {
      return false;
    }
    case 2: {
      return false;
    }
    case 3: {
      return false;
    }
    case 4: {
      return false;
    }
    case 5: {
      return false;
    }
    case 6: {
      return false;
    }
    default: {
      return false;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__postfx15PostPlanRequest32default__hdr__silhouette_2einner(width, height, device_generation, target_generation, requested_sample_count, operator) {
  return new _M0TP39hoskinson9jenevelle10v5__postfx15PostPlanRequest(width, height, device_generation, target_generation, requested_sample_count, true, _M0MP39hoskinson9jenevelle10v5__postfx12BloomProfile28default__linear__hdr_2einner(true, 1, 0.35, 4), _M0MP39hoskinson9jenevelle10v5__postfx14ToneMapProfile12default__for(operator, _M0DTPC16option6OptionGdE4None__), 1, true);
}
function _M0MP39hoskinson9jenevelle10v5__postfx15PostPlanRequest24default__hdr__silhouette(width$46$opt, height$46$opt, device_generation$46$opt, target_generation$46$opt, requested_sample_count$46$opt, operator$46$opt) {
  let width;
  if (width$46$opt === undefined) {
    width = 1280;
  } else {
    const _Some = width$46$opt;
    width = _Some;
  }
  let height;
  if (height$46$opt === undefined) {
    height = 720;
  } else {
    const _Some = height$46$opt;
    height = _Some;
  }
  let device_generation;
  if (device_generation$46$opt === undefined) {
    device_generation = 1;
  } else {
    const _Some = device_generation$46$opt;
    device_generation = _Some;
  }
  let target_generation;
  if (target_generation$46$opt === undefined) {
    target_generation = 1;
  } else {
    const _Some = target_generation$46$opt;
    target_generation = _Some;
  }
  let requested_sample_count;
  if (requested_sample_count$46$opt === undefined) {
    requested_sample_count = 4;
  } else {
    const _Some = requested_sample_count$46$opt;
    requested_sample_count = _Some;
  }
  let operator;
  if (operator$46$opt === undefined) {
    operator = 0;
  } else {
    const _Some = operator$46$opt;
    operator = _Some;
  }
  return _M0MP39hoskinson9jenevelle10v5__postfx15PostPlanRequest32default__hdr__silhouette_2einner(width, height, device_generation, target_generation, requested_sample_count, operator);
}
function _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(decisions, kind) {
  const _bind = decisions.len;
  const _bind$2 = decisions.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const d = _bind$2[_];
      if (_M0IP39hoskinson9jenevelle10v5__postfx16OptionalPassKindPB2Eq5equal(d.pass_kind, kind)) {
        return d;
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__config(tm) {
  if (tm.exposure_applications !== 1) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23DuplicateExposureHazard(tm.exposure_applications));
  }
  let _tmp;
  const _p = tm.exposure;
  if (!(_p === _p && _p - _p === 0)) {
    _tmp = true;
  } else {
    _tmp = tm.exposure <= 0;
  }
  if (_tmp) {
    return _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4254;
  }
  const _p$2 = tm.working_space;
  const _p$3 = "linear-srgb-rec709";
  if (!(_p$2 === _p$3)) {
    return _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4256;
  }
  const _p$4 = tm.threejs_ref_commit;
  const _p$5 = "fd2bd09ef84abb6c80d825066d193812aed1e1e4";
  if (!(_p$4 === _p$5)) {
    return _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__configN6constrS4258;
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(undefined);
}
function _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__config(bloom) {
  if (!bloom.enabled) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(undefined);
  }
  if (!bloom.evaluated_pre_tonemap) {
    return _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4261;
  }
  let _tmp;
  const _p = bloom.threshold_linear;
  if (!(_p === _p && _p - _p === 0)) {
    _tmp = true;
  } else {
    _tmp = bloom.threshold_linear < 0;
  }
  if (_tmp) {
    return _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4263;
  }
  let _tmp$2;
  const _p$2 = bloom.intensity;
  if (!(_p$2 === _p$2 && _p$2 - _p$2 === 0)) {
    _tmp$2 = true;
  } else {
    _tmp$2 = bloom.intensity < 0;
  }
  if (_tmp$2) {
    return _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4265;
  }
  if (bloom.mip_levels < 1 || bloom.mip_levels > 8) {
    return _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4267;
  }
  const _p$3 = bloom.separable_axis_order;
  const _p$4 = "horizontal_then_vertical";
  if (!(_p$3 === _p$4)) {
    return _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__configN6constrS4269;
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(undefined);
}
function _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(handles, handle_id) {
  const _bind = handles.len;
  const _bind$2 = handles.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const h = _bind$2[_];
      if (h.handle_id === handle_id) {
        return h;
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FP39hoskinson9jenevelle10v5__postfx22resolve__unit15__roles(plan) {
  let opaque_role = 0;
  let fg_role = 0;
  const _bind = plan.passes;
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const p = _bind$3[_];
      const _bind$4 = p.kind;
      switch (_bind$4.$tag) {
        case 4: {
          let reads_ssao = false;
          let reads_snap = false;
          const _bind$5 = p.reads;
          const _bind$6 = _bind$5.len;
          const _bind$7 = _bind$5.buf;
          let _tmp$2 = 0;
          while (true) {
            const _$2 = _tmp$2;
            if (_$2 < _bind$6) {
              const rid = _bind$7[_$2];
              const _bind$8 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
              if (_bind$8 === undefined) {
              } else {
                const _Some = _bind$8;
                const _h = _Some;
                const _bind$9 = _h.role;
                switch (_bind$9.$tag) {
                  case 7: {
                    reads_ssao = true;
                    break;
                  }
                  case 4: {
                    reads_snap = true;
                    break;
                  }
                }
              }
              _tmp$2 = _$2 + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          if (reads_snap) {
            return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError21Unit15BindingConflict(p.pass_id, "SPEC-R2-L01 violation: opaque/masked pass cannot bind opaque_snapshot on unit 15"));
          }
          opaque_role = reads_ssao ? 1 : 0;
          break;
        }
        case 6: {
          let reads_ssao$2 = false;
          let reads_snap$2 = false;
          const _bind$8 = p.reads;
          const _bind$9 = _bind$8.len;
          const _bind$10 = _bind$8.buf;
          let _tmp$3 = 0;
          while (true) {
            const _$2 = _tmp$3;
            if (_$2 < _bind$9) {
              const rid = _bind$10[_$2];
              const _bind$11 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
              if (_bind$11 === undefined) {
              } else {
                const _Some = _bind$11;
                const _h = _Some;
                const _bind$12 = _h.role;
                switch (_bind$12.$tag) {
                  case 7: {
                    reads_ssao$2 = true;
                    break;
                  }
                  case 4: {
                    reads_snap$2 = true;
                    break;
                  }
                }
              }
              _tmp$3 = _$2 + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          if (reads_ssao$2) {
            return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError21Unit15BindingConflict(p.pass_id, "SPEC-R2-L01 violation: transmissive/blended foreground pass cannot bind SSAO on unit 15 alongside opaque_snapshot"));
          }
          fg_role = reads_snap$2 ? 2 : 0;
          break;
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10Unit15RoleRP39hoskinson9jenevelle10v5__postfx10Unit15RoleERP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok({ _0: opaque_role, _1: fg_role });
}
function _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(base, level) {
  let d = base;
  let _tmp = 0;
  while (true) {
    const _i = _tmp;
    if (_i <= level) {
      d = d / 2 | 0;
      if (d < 1) {
        d = 1;
      }
      _tmp = _i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return d;
}
function _M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(xs, target) {
  const _bind = xs.len;
  const _bind$2 = xs.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const x = _bind$2[_];
      if (x === target) {
        return true;
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP39hoskinson9jenevelle10v5__postfx19detect__pass__cycleN3dfsS4324(_env, u) {
  const adj = _env._5;
  const color = _env._4;
  const cycle_ids = _env._3;
  const plan = _env._2;
  const found = _env._1;
  const parent = _env._0;
  if (found.val) {
    return undefined;
  }
  if (u < 0 || u >= color.len) {
    $panic();
  }
  color.buf[u] = 1;
  if (u < 0 || u >= adj.len) {
    $panic();
  }
  const _bind = adj.buf[u];
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const v = _bind$3[_];
      if (found.val) {
        return undefined;
      }
      if (v < 0 || v >= color.len) {
        $panic();
      }
      if (color.buf[v] === 1) {
        found.val = true;
        const _bind$4 = plan.passes;
        if (v < 0 || v >= _bind$4.len) {
          $panic();
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(cycle_ids, _bind$4.buf[v].pass_id);
        let cur = u;
        while (true) {
          if (cur !== -1 && cur !== v) {
            const _bind$5 = plan.passes;
            const _bind$6 = cur;
            if (_bind$6 < 0 || _bind$6 >= _bind$5.len) {
              $panic();
            }
            _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(cycle_ids, _bind$5.buf[_bind$6].pass_id);
            const _bind$7 = cur;
            if (_bind$7 < 0 || _bind$7 >= parent.len) {
              $panic();
            }
            cur = parent.buf[_bind$7];
            continue;
          } else {
            break;
          }
        }
        return undefined;
      } else {
        if (v < 0 || v >= color.len) {
          $panic();
        }
        if (color.buf[v] === 0) {
          if (v < 0 || v >= parent.len) {
            $panic();
          }
          parent.buf[v] = u;
          _M0FP39hoskinson9jenevelle10v5__postfx19detect__pass__cycleN3dfsS4324(_env, v);
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (u < 0 || u >= color.len) {
    $panic();
  }
  color.buf[u] = 2;
}
function _M0FP39hoskinson9jenevelle10v5__postfx19detect__pass__cycle(plan) {
  const n = plan.passes.len;
  const adj = new _M0TPB5ArrayGRPB5ArrayGiEE([], 0);
  let _tmp = 0;
  while (true) {
    const _i = _tmp;
    if (_i < n) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(adj, new _M0TPB5ArrayGiE([], 0));
      _tmp = _i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$2 = 0;
  while (true) {
    const r_idx = _tmp$2;
    if (r_idx < n) {
      const _bind = plan.passes;
      if (r_idx < 0 || r_idx >= _bind.len) {
        $panic();
      }
      const reader = _bind.buf[r_idx];
      const _bind$2 = reader.reads;
      const _bind$3 = _bind$2.len;
      const _bind$4 = _bind$2.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$3) {
          const h_id = _bind$4[_];
          const handle_opt = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, h_id);
          let is_scene_multistage;
          if (handle_opt === undefined) {
            is_scene_multistage = false;
          } else {
            const _Some = handle_opt;
            const _h = _Some;
            is_scene_multistage = _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor__) || _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__);
          }
          let _tmp$4 = 0;
          while (true) {
            const w_idx = _tmp$4;
            if (w_idx < n) {
              _L: {
                if (w_idx === r_idx) {
                  break _L;
                }
                const _bind$5 = plan.passes;
                if (w_idx < 0 || w_idx >= _bind$5.len) {
                  $panic();
                }
                const writer = _bind$5.buf[w_idx];
                if (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(writer.writes, h_id)) {
                  if (is_scene_multistage && (_M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(reader.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve__) && _M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(writer.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent__))) {
                    break _L;
                  }
                  if (w_idx < 0 || w_idx >= adj.len) {
                    $panic();
                  }
                  if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(adj.buf[w_idx], r_idx)) {
                    if (w_idx < 0 || w_idx >= adj.len) {
                      $panic();
                    }
                    _M0MPC15array5Array4pushGiE(adj.buf[w_idx], r_idx);
                  }
                }
                break _L;
              }
              _tmp$4 = w_idx + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$2 = r_idx + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const color = new _M0TPB5ArrayGiE([], 0);
  const parent = new _M0TPB5ArrayGiE([], 0);
  let _tmp$3 = 0;
  while (true) {
    const _i = _tmp$3;
    if (_i < n) {
      _M0MPC15array5Array4pushGiE(color, 0);
      _M0MPC15array5Array4pushGiE(parent, -1);
      _tmp$3 = _i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const cycle_ids = new _M0TPB5ArrayGsE([], 0);
  const found = new _M0TPB8MutLocalGbE(false);
  const _env = { _0: parent, _1: found, _2: plan, _3: cycle_ids, _4: color, _5: adj };
  let _tmp$4 = 0;
  while (true) {
    const i = _tmp$4;
    if (i < n) {
      let _tmp$5;
      if (i < 0 || i >= color.len) {
        $panic();
      }
      if (color.buf[i] === 0) {
        _tmp$5 = !found.val;
      } else {
        _tmp$5 = false;
      }
      if (_tmp$5) {
        _M0FP39hoskinson9jenevelle10v5__postfx19detect__pass__cycleN3dfsS4324(_env, i);
      }
      _tmp$4 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return found.val ? cycle_ids : undefined;
}
function _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(probe, requested_sample_count) {
  const reasons = new _M0TPB5ArrayGsE([], 0);
  const hp = probe.hdr_probe;
  if (requested_sample_count < 1) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "invalid_sample_count");
  }
  const _bind = probe.backend;
  if (_bind === 0) {
    if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx16AttachmentFormatE(hp.format, 0) && _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx16AttachmentFormatE(hp.format, 2)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "webgpu_requires_rgba16float_or_rg11b10ufloat");
    }
  } else {
    if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx16AttachmentFormatE(hp.format, 1) && _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx16AttachmentFormatE(hp.format, 2)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "webgl2_requires_rgba16f_half_float_or_rg11b10ufloat");
    }
    if (_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(hp.format, 1) && !hp.pixel_type_half_float) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "webgl2_missing_half_float_pixel_type");
    }
  }
  if (!hp.texture_format_supported) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_texture_format_unsupported");
  }
  if (!hp.color_renderable) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_color_attachment_not_renderable");
  }
  if (!hp.blending_supported) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_blending_unsupported");
  }
  if (!hp.framebuffer_complete) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_framebuffer_incomplete");
  }
  if (!probe.depth_attachment_complete) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "depth_attachment_incomplete");
  }
  if (requested_sample_count > 1 && !hp.msaa_resolve_supported) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_msaa_resolve_unsupported");
  }
  if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(hp.supported_sample_counts, requested_sample_count)) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "hdr_sample_count_unsupported");
  }
  return { _0: reasons.len === 0, _1: reasons };
}
function _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__plan(plan, probe) {
  if (plan.width <= 0 || plan.height <= 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidDimensions(plan.width, plan.height));
  }
  if (plan.device_generation < 1 || plan.target_generation < 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidGeneration(plan.device_generation, plan.target_generation));
  }
  if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx13RenderBackendE(plan.backend, probe.backend) || _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx13RenderBackendE(plan.profile.backend, probe.backend)) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4385;
  }
  if (_M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(plan.profile.kind, 4)) {
    if (!plan.profile.preserves_visible_checkpoint) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4387;
    }
    if (plan.passes.len !== 0) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4389;
    }
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummary(true, true, true, true, true, true, true, true, true, true, true, true, true, true, 0, plan.handles.len));
  }
  const kernel_diag = new _M0TPB8MutLocalGORP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE(undefined);
  let profile_supported = true;
  if (plan.profile.hdr_enabled) {
    if (!probe.hdr_probe.framebuffer_complete) {
      profile_supported = false;
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28IncompleteFramebufferRefused(probe.backend, probe.hdr_probe.format);
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
    } else {
      const _bind = _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(probe, plan.profile.sample_count);
      const _hdr_ok = _bind._0;
      const _reasons = _bind._1;
      if (!_hdr_ok) {
        profile_supported = false;
        let msg;
        if (_reasons.len > 0) {
          if (0 >= _reasons.len) {
            $panic();
          }
          msg = _reasons.buf[0];
        } else {
          msg = "hdr_probe_failed";
        }
        const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18CapabilityMismatch("hdr_profile", msg);
        const _p$2 = kernel_diag.val;
        if (_p$2 === undefined) {
          kernel_diag.val = _p;
        }
      }
    }
  } else {
    if (_M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(plan.profile.kind, 3)) {
      if (!probe.ldr_probe.framebuffer_complete) {
        profile_supported = false;
        const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError28IncompleteFramebufferRefused(probe.backend, probe.ldr_probe.format);
        const _p$2 = kernel_diag.val;
        if (_p$2 === undefined) {
          kernel_diag.val = _p;
        }
      } else {
        if (!probe.ldr_probe.color_renderable || !probe.ldr_probe.blending_supported) {
          profile_supported = false;
          const _p = kernel_diag.val;
          if (_p === undefined) {
            kernel_diag.val = _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4390;
          }
        }
      }
    }
  }
  const seen_handles = new _M0TPB5ArrayGiE([], 0);
  let effective_handle_target_gen = plan.target_generation;
  const _bind = plan.handles;
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const h = _bind$3[_];
      if (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(seen_handles, h.handle_id)) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17DuplicateHandleId(h.handle_id));
      }
      _M0MPC15array5Array4pushGiE(seen_handles, h.handle_id);
      if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx15HandleLifecycleE(h.lifecycle, 1)) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20RetiredHandleRefused("handle_table", h.handle_id));
      }
      const _p = plan.device_generation;
      const _p$2 = h.device_generation;
      if (!(_p >= 1 && _p$2 === _p)) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22StaleGenerationRefused(plan.device_generation, h.device_generation, plan.target_generation, h.target_generation));
      }
      const _p$3 = plan.target_generation;
      const _p$4 = h.target_generation;
      if (!(_p$3 >= 1 && _p$4 === _p$3)) {
        effective_handle_target_gen = h.target_generation;
        const _p$5 = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22StaleGenerationRefused(plan.device_generation, h.device_generation, plan.target_generation, h.target_generation);
        const _p$6 = kernel_diag.val;
        if (_p$6 === undefined) {
          kernel_diag.val = _p$5;
        }
      }
      let lvl;
      _L: {
        _L$2: {
          const _bind$4 = h.role;
          switch (_bind$4.$tag) {
            case 9: {
              const _BloomDownsampleMip = _bind$4;
              const _lvl = _BloomDownsampleMip._0;
              lvl = _lvl;
              break _L$2;
            }
            case 10: {
              const _BloomUpsampleMip = _bind$4;
              const _lvl$2 = _BloomUpsampleMip._0;
              lvl = _lvl$2;
              break _L$2;
            }
            default: {
              if (h.width !== plan.width || h.height !== plan.height) {
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DimensionMismatchRefused(h.handle_id, plan.width, plan.height, h.width, h.height));
              }
            }
          }
          break _L;
        }
        const ew = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(plan.width, lvl);
        const eh = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(plan.height, lvl);
        if (h.width !== ew || h.height !== eh) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DimensionMismatchRefused(h.handle_id, ew, eh, h.width, h.height));
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const seen_pass_ids = new _M0TPB5ArrayGsE([], 0);
  const written_unique_handles = new _M0TPB5ArrayGiE([], 0);
  let has_rw_feedback = false;
  let distinct_write_attachments = true;
  let producers_compatible = true;
  let ssao_single_sample_replay = true;
  const _bind$4 = plan.passes;
  const _bind$5 = _bind$4.len;
  const _bind$6 = _bind$4.buf;
  let _tmp$2 = 0;
  while (true) {
    const _ = _tmp$2;
    if (_ < _bind$5) {
      const pass = _bind$6[_];
      const _bind$7 = seen_pass_ids.len;
      const _bind$8 = seen_pass_ids.buf;
      let _tmp$3 = 0;
      while (true) {
        const _$2 = _tmp$3;
        if (_$2 < _bind$7) {
          const prev_id = _bind$8[_$2];
          if (prev_id === pass.pass_id) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError15DuplicatePassId(pass.pass_id));
          }
          _tmp$3 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(seen_pass_ids, pass.pass_id);
      if (pass.uses_msaa_depth_blit) {
        let bad_id;
        if (pass.reads.len > 0) {
          const _bind$9 = pass.reads;
          if (0 >= _bind$9.len) {
            $panic();
          }
          bad_id = _bind$9.buf[0];
        } else {
          bad_id = -1;
        }
        ssao_single_sample_replay = false;
        producers_compatible = false;
        const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused(pass.pass_id, bad_id, "backend-native MSAA depth blit is strictly prohibited");
        const _p$2 = kernel_diag.val;
        if (_p$2 === undefined) {
          kernel_diag.val = _p;
        }
      }
      const _bind$9 = pass.reads;
      const _bind$10 = _bind$9.len;
      const _bind$11 = _bind$9.buf;
      let _tmp$4 = 0;
      while (true) {
        const _$2 = _tmp$4;
        if (_$2 < _bind$10) {
          const rid = _bind$11[_$2];
          const _bind$12 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
          if (_bind$12 === undefined) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference(pass.pass_id, rid));
          }
          _tmp$4 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$12 = pass.writes;
      const _bind$13 = _bind$12.len;
      const _bind$14 = _bind$12.buf;
      let _tmp$5 = 0;
      while (true) {
        const _$2 = _tmp$5;
        if (_$2 < _bind$13) {
          const wid = _bind$14[_$2];
          const _bind$15 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, wid);
          if (_bind$15 === undefined) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference(pass.pass_id, wid));
          }
          _tmp$5 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$15 = pass.resolve_source;
      if (_bind$15 === undefined) {
      } else {
        const _Some = _bind$15;
        const _src = _Some;
        const _bind$16 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, _src);
        if (_bind$16 === undefined) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference(pass.pass_id, _src));
        }
      }
      const _bind$16 = pass.resolve_target;
      if (_bind$16 === undefined) {
      } else {
        const _Some = _bind$16;
        const _tgt = _Some;
        const _bind$17 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, _tgt);
        if (_bind$17 === undefined) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnknownHandleReference(pass.pass_id, _tgt));
        }
      }
      const _bind$17 = pass.reads;
      const _bind$18 = _bind$17.len;
      const _bind$19 = _bind$17.buf;
      let _tmp$6 = 0;
      while (true) {
        const _$2 = _tmp$6;
        if (_$2 < _bind$18) {
          const rid = _bind$19[_$2];
          if (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(pass.writes, rid)) {
            has_rw_feedback = true;
            const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ReadWriteFeedbackHazard(pass.pass_id, rid);
            const _p$2 = kernel_diag.val;
            if (_p$2 === undefined) {
              kernel_diag.val = _p;
            }
          }
          _tmp$6 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$20 = pass.resolve_source;
      const _bind$21 = pass.resolve_target;
      if (_bind$20 === undefined) {
      } else {
        const _Some = _bind$20;
        const _s = _Some;
        if (_bind$21 === undefined) {
        } else {
          const _Some$2 = _bind$21;
          const _t = _Some$2;
          if (_s === _t) {
            has_rw_feedback = true;
            const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ReadWriteFeedbackHazard(pass.pass_id, _s);
            const _p$2 = kernel_diag.val;
            if (_p$2 === undefined) {
              kernel_diag.val = _p;
            }
          }
        }
      }
      const local_writes = new _M0TPB5ArrayGiE([], 0);
      const _bind$22 = pass.writes;
      const _bind$23 = _bind$22.len;
      const _bind$24 = _bind$22.buf;
      let _tmp$7 = 0;
      while (true) {
        const _$2 = _tmp$7;
        if (_$2 < _bind$23) {
          const wid = _bind$24[_$2];
          if (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(local_writes, wid)) {
            distinct_write_attachments = false;
            const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError19PingPongAliasHazard(pass.pass_id, wid);
            const _p$2 = kernel_diag.val;
            if (_p$2 === undefined) {
              kernel_diag.val = _p;
            }
          }
          _M0MPC15array5Array4pushGiE(local_writes, wid);
          const _bind$25 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, wid);
          if (_bind$25 === undefined) {
          } else {
            const _Some = _bind$25;
            const _h = _Some;
            const shared_scene_target = (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor__) || _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__)) && (_M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(pass.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene__) || _M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(pass.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent__));
            if (!shared_scene_target) {
              if (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(written_unique_handles, wid)) {
                distinct_write_attachments = false;
                const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError19PingPongAliasHazard(pass.pass_id, wid);
                const _p$2 = kernel_diag.val;
                if (_p$2 === undefined) {
                  kernel_diag.val = _p;
                }
              }
              _M0MPC15array5Array4pushGiE(written_unique_handles, wid);
            }
          }
          _tmp$7 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const is_ssao_or_post = _M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(pass.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay__) || (_M0IP39hoskinson9jenevelle10v5__postfx12PostPassKindPB2Eq5equal(pass.kind, _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion__) || _M0MP39hoskinson9jenevelle10v5__postfx12PostPassKind25is__post__sampling__stage(pass.kind));
      if (is_ssao_or_post) {
        const limit = probe.max_pass_descriptor_textures < 4 ? probe.max_pass_descriptor_textures : 4;
        const effective_count = pass.descriptor_texture_count > pass.reads.len ? pass.descriptor_texture_count : pass.reads.len;
        if (effective_count > limit) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError35PassDescriptorTextureBudgetExceeded(pass.pass_id, effective_count, limit));
        }
      }
      _tmp$2 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$7 = _M0FP39hoskinson9jenevelle10v5__postfx19detect__pass__cycle(plan);
  let acyclic;
  if (_bind$7 === undefined) {
    acyclic = true;
  } else {
    const _Some = _bind$7;
    const _cycle_ids = _Some;
    const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError16CyclicDependency(_cycle_ids);
    const _p$2 = kernel_diag.val;
    if (_p$2 === undefined) {
      kernel_diag.val = _p;
    }
    acyclic = false;
  }
  const produced = new _M0TPB5ArrayGiE([], 0);
  const _bind$8 = plan.handles;
  const _bind$9 = _bind$8.len;
  const _bind$10 = _bind$8.buf;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp$3;
    if (_ < _bind$9) {
      const h = _bind$10[_];
      if (h.is_external_upstream) {
        _M0MPC15array5Array4pushGiE(produced, h.handle_id);
      }
      _tmp$3 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$11 = plan.passes;
  const _bind$12 = _bind$11.len;
  const _bind$13 = _bind$11.buf;
  let _tmp$4 = 0;
  while (true) {
    const _ = _tmp$4;
    if (_ < _bind$12) {
      const pass = _bind$13[_];
      const _bind$14 = pass.reads;
      const _bind$15 = _bind$14.len;
      const _bind$16 = _bind$14.buf;
      let _tmp$5 = 0;
      while (true) {
        const _$2 = _tmp$5;
        if (_$2 < _bind$15) {
          const rid = _bind$16[_$2];
          if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(produced, rid)) {
            producers_compatible = false;
            const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError14UnresolvedRead(pass.pass_id, rid);
            const _p$2 = kernel_diag.val;
            if (_p$2 === undefined) {
              kernel_diag.val = _p;
            }
          }
          _tmp$5 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$17 = pass.resolve_source;
      if (_bind$17 === undefined) {
      } else {
        const _Some = _bind$17;
        const _src = _Some;
        if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(produced, _src)) {
          producers_compatible = false;
          const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError14UnresolvedRead(pass.pass_id, _src);
          const _p$2 = kernel_diag.val;
          if (_p$2 === undefined) {
            kernel_diag.val = _p;
          }
        }
      }
      const _bind$18 = pass.writes;
      const _bind$19 = _bind$18.len;
      const _bind$20 = _bind$18.buf;
      let _tmp$6 = 0;
      while (true) {
        const _$2 = _tmp$6;
        if (_$2 < _bind$19) {
          const wid = _bind$20[_$2];
          if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(produced, wid)) {
            _M0MPC15array5Array4pushGiE(produced, wid);
          }
          _tmp$6 = _$2 + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$21 = pass.resolve_target;
      if (_bind$21 === undefined) {
      } else {
        const _Some = _bind$21;
        const _tgt = _Some;
        if (!_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(produced, _tgt)) {
          _M0MPC15array5Array4pushGiE(produced, _tgt);
        }
      }
      _tmp$4 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let idx_ssao_replay = -1;
  let idx_ssao_occ = -1;
  let idx_opaque = -1;
  let idx_opaque_snap = -1;
  let idx_foreground = -1;
  let idx_final_resolve = -1;
  let idx_tonemap = -1;
  let idx_sdr_aa = -1;
  let idx_present = -1;
  let first_post_idx = -1;
  const bloom_indices = new _M0TPB5ArrayGiE([], 0);
  let _tmp$5 = 0;
  while (true) {
    const i = _tmp$5;
    if (i < plan.passes.len) {
      const _bind$14 = plan.passes;
      if (i < 0 || i >= _bind$14.len) {
        $panic();
      }
      const p = _bind$14.buf[i];
      if (_M0MP39hoskinson9jenevelle10v5__postfx12PostPassKind25is__post__sampling__stage(p.kind) && first_post_idx < 0) {
        first_post_idx = i;
      }
      _L: {
        _L$2: {
          const _bind$15 = p.kind;
          switch (_bind$15.$tag) {
            case 2: {
              idx_ssao_replay = i;
              break;
            }
            case 3: {
              idx_ssao_occ = i;
              break;
            }
            case 4: {
              idx_opaque = i;
              break;
            }
            case 5: {
              idx_opaque_snap = i;
              break;
            }
            case 6: {
              idx_foreground = i;
              break;
            }
            case 7: {
              idx_final_resolve = i;
              break;
            }
            case 8: {
              break _L$2;
            }
            case 9: {
              break _L$2;
            }
            case 10: {
              break _L$2;
            }
            case 11: {
              idx_tonemap = i;
              break;
            }
            case 12: {
              idx_sdr_aa = i;
              break;
            }
            case 13: {
              idx_present = i;
              break;
            }
            case 0: {
              break;
            }
          }
          break _L;
        }
        _M0MPC15array5Array4pushGiE(bloom_indices, i);
      }
      _tmp$5 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let has_final_resolve = false;
  let keeps_msaa_depth = false;
  let snap_target_id = -1;
  if (idx_opaque >= 0 && (idx_opaque_snap >= 0 && (idx_foreground >= 0 && (idx_final_resolve >= 0 && (idx_tonemap >= 0 && idx_present >= 0))))) {
    if (idx_final_resolve < idx_foreground) {
      const _bind$14 = plan.passes;
      const _bind$15 = idx_final_resolve;
      if (_bind$15 < 0 || _bind$15 >= _bind$14.len) {
        $panic();
      }
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(_bind$14.buf[_bind$15].pass_id, "final color resolve executed before transmissive/transparent foreground pass");
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
    }
    const _bind$14 = plan.passes;
    const _bind$15 = idx_opaque;
    if (_bind$15 < 0 || _bind$15 >= _bind$14.len) {
      $panic();
    }
    const opaque_pass = _bind$14.buf[_bind$15];
    const _bind$16 = plan.passes;
    const _bind$17 = idx_opaque_snap;
    if (_bind$17 < 0 || _bind$17 >= _bind$16.len) {
      $panic();
    }
    const snap_pass = _bind$16.buf[_bind$17];
    const _bind$18 = plan.passes;
    const _bind$19 = idx_foreground;
    if (_bind$19 < 0 || _bind$19 >= _bind$18.len) {
      $panic();
    }
    const fg_pass = _bind$18.buf[_bind$19];
    const _bind$20 = plan.passes;
    const _bind$21 = idx_final_resolve;
    if (_bind$21 < 0 || _bind$21 >= _bind$20.len) {
      $panic();
    }
    const final_pass = _bind$20.buf[_bind$21];
    let opaque_color_id = -1;
    let opaque_depth_id = -1;
    const _bind$22 = opaque_pass.writes;
    const _bind$23 = _bind$22.len;
    const _bind$24 = _bind$22.buf;
    let _tmp$6 = 0;
    while (true) {
      const _ = _tmp$6;
      if (_ < _bind$23) {
        const wid = _bind$24[_];
        const _bind$25 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, wid);
        if (_bind$25 === undefined) {
        } else {
          const _Some = _bind$25;
          const _h = _Some;
          const _bind$26 = _h.role;
          switch (_bind$26.$tag) {
            case 2: {
              opaque_color_id = wid;
              break;
            }
            case 3: {
              opaque_depth_id = wid;
              break;
            }
          }
        }
        _tmp$6 = _ + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _bind$25 = snap_pass.resolve_target;
    let snap_target_ok;
    if (_bind$25 === undefined) {
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(snap_pass.pass_id, "opaque snapshot resolve must declare resolve_target");
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
      snap_target_ok = false;
    } else {
      const _Some = _bind$25;
      const _tid = _Some;
      const _bind$26 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, _tid);
      if (_bind$26 === undefined) {
        snap_target_ok = false;
      } else {
        const _Some$2 = _bind$26;
        const _h = _Some$2;
        if (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot__) && _h.sample_count === 1) {
          snap_target_id = _tid;
          snap_target_ok = true;
        } else {
          const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(snap_pass.pass_id, "opaque snapshot resolve target must be distinct single-sample OpaqueSnapshot");
          const _p$2 = kernel_diag.val;
          if (_p$2 === undefined) {
            kernel_diag.val = _p;
          }
          snap_target_ok = false;
        }
      }
    }
    const fg_depth_ok = opaque_color_id >= 0 && (opaque_depth_id >= 0 && (snap_pass.preserves_msaa_color && (snap_pass.preserves_msaa_depth && (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(fg_pass.writes, opaque_color_id) && (_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(fg_pass.writes, opaque_depth_id) && (fg_pass.preserves_msaa_depth && (fg_pass.depth_test_enabled && fg_pass.alpha_blend_depth_write_disabled)))))));
    if (!fg_depth_ok) {
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23ForegroundMsaaDepthLost(fg_pass.pass_id, "foreground pass must retain original MSAA color+depth, keep depth test, and disable alpha-blend depth writes");
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
    }
    if (!snap_target_ok || !_M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(fg_pass.reads, snap_target_id)) {
      producers_compatible = false;
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(fg_pass.pass_id, "transmissive foreground pass must sample resolved OpaqueSnapshot");
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
    }
    keeps_msaa_depth = fg_depth_ok;
    const _bind$26 = final_pass.resolve_target;
    let final_target_ok;
    if (_bind$26 === undefined) {
      const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(final_pass.pass_id, "final color resolve must declare resolve_target");
      const _p$2 = kernel_diag.val;
      if (_p$2 === undefined) {
        kernel_diag.val = _p;
      }
      final_target_ok = false;
    } else {
      const _Some = _bind$26;
      const _tid = _Some;
      const _bind$27 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, _tid);
      if (_bind$27 === undefined) {
        final_target_ok = false;
      } else {
        const _Some$2 = _bind$27;
        const _h = _Some$2;
        if (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor__) && (_h.sample_count === 1 && _tid !== snap_target_id)) {
          final_target_ok = true;
        } else {
          const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(final_pass.pass_id, "final resolve target must be single-sample FinalResolvedColor distinct from OpaqueSnapshot");
          const _p$2 = kernel_diag.val;
          if (_p$2 === undefined) {
            kernel_diag.val = _p;
          }
          final_target_ok = false;
        }
      }
    }
    has_final_resolve = final_target_ok && idx_final_resolve > idx_foreground;
    let _tmp$7 = 0;
    while (true) {
      const i = _tmp$7;
      if (i < plan.passes.len) {
        const _bind$27 = plan.passes;
        if (i < 0 || i >= _bind$27.len) {
          $panic();
        }
        const p = _bind$27.buf[i];
        if (_M0MP39hoskinson9jenevelle10v5__postfx12PostPassKind25is__post__sampling__stage(p.kind)) {
          if (i <= idx_final_resolve) {
            has_final_resolve = false;
            const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(p.pass_id, "post pass executed before final color resolve");
            const _p$2 = kernel_diag.val;
            if (_p$2 === undefined) {
              kernel_diag.val = _p;
            }
          }
          const _bind$28 = p.reads;
          const _bind$29 = _bind$28.len;
          const _bind$30 = _bind$28.buf;
          let _tmp$8 = 0;
          while (true) {
            const _ = _tmp$8;
            if (_ < _bind$29) {
              const rid = _bind$30[_];
              const _bind$31 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
              if (_bind$31 === undefined) {
              } else {
                const _Some = _bind$31;
                const _h = _Some;
                if (_h.sample_count > 1) {
                  producers_compatible = false;
                  has_final_resolve = false;
                  const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError22UnresolvedMsaaPostRead(p.pass_id, rid);
                  const _p$2 = kernel_diag.val;
                  if (_p$2 === undefined) {
                    kernel_diag.val = _p;
                  }
                }
                if (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot__) || rid === snap_target_id) {
                  producers_compatible = false;
                  has_final_resolve = false;
                  const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18EarlyResolveHazard(p.pass_id, "post pass sampled pre-foreground OpaqueSnapshot instead of FinalResolvedColor");
                  const _p$2 = kernel_diag.val;
                  if (_p$2 === undefined) {
                    kernel_diag.val = _p;
                  }
                }
              }
              _tmp$8 = _ + 1 | 0;
              continue;
            } else {
              break;
            }
          }
        }
        _tmp$7 = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  } else {
    const _p = kernel_diag.val;
    if (_p === undefined) {
      kernel_diag.val = _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4391;
    }
  }
  const ssao_present = idx_ssao_replay >= 0 || idx_ssao_occ >= 0;
  if (ssao_present) {
    if (idx_ssao_replay < 0 || (idx_ssao_occ < 0 || !(idx_ssao_replay < idx_ssao_occ))) {
      ssao_single_sample_replay = false;
      const _p = kernel_diag.val;
      if (_p === undefined) {
        kernel_diag.val = _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4392;
      }
    } else {
      const _bind$14 = plan.passes;
      const _bind$15 = idx_ssao_replay;
      if (_bind$15 < 0 || _bind$15 >= _bind$14.len) {
        $panic();
      }
      const replay_pass = _bind$14.buf[_bind$15];
      const _bind$16 = plan.passes;
      const _bind$17 = idx_ssao_occ;
      if (_bind$17 < 0 || _bind$17 >= _bind$16.len) {
        $panic();
      }
      const occ_pass = _bind$16.buf[_bind$17];
      const _bind$18 = replay_pass.reads;
      const _bind$19 = _bind$18.len;
      const _bind$20 = _bind$18.buf;
      let _tmp$6 = 0;
      while (true) {
        const _ = _tmp$6;
        if (_ < _bind$19) {
          const rid = _bind$20[_];
          const _bind$21 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
          if (_bind$21 === undefined) {
          } else {
            const _Some = _bind$21;
            const _h = _Some;
            if (_h.sample_count > 1 || _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__)) {
              ssao_single_sample_replay = false;
              const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused(replay_pass.pass_id, rid, "SSAO replay cannot read or blit SceneDepth / MSAA attachment");
              const _p$2 = kernel_diag.val;
              if (_p$2 === undefined) {
                kernel_diag.val = _p;
              }
            }
          }
          _tmp$6 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      let wrote_ssao_depth = false;
      let wrote_ssao_normal = false;
      const _bind$21 = replay_pass.writes;
      const _bind$22 = _bind$21.len;
      const _bind$23 = _bind$21.buf;
      let _tmp$7 = 0;
      while (true) {
        const _ = _tmp$7;
        if (_ < _bind$22) {
          const wid = _bind$23[_];
          const _bind$24 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, wid);
          if (_bind$24 === undefined) {
          } else {
            const _Some = _bind$24;
            const _h = _Some;
            if (_h.sample_count !== 1) {
              ssao_single_sample_replay = false;
              const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused(replay_pass.pass_id, wid, "SSAO replay outputs must be single-sample");
              const _p$2 = kernel_diag.val;
              if (_p$2 === undefined) {
                kernel_diag.val = _p;
              }
            }
            const _bind$25 = _h.role;
            switch (_bind$25.$tag) {
              case 5: {
                wrote_ssao_depth = true;
                break;
              }
              case 6: {
                wrote_ssao_normal = true;
                break;
              }
            }
          }
          _tmp$7 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (!wrote_ssao_depth || !wrote_ssao_normal) {
        ssao_single_sample_replay = false;
        const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource(replay_pass.pass_id, -1, "SSAO replay must write both single-sample SsaoReplayDepth and SsaoReplayViewNormal");
        const _p$2 = kernel_diag.val;
        if (_p$2 === undefined) {
          kernel_diag.val = _p;
        }
      }
      let read_ssao_depth = false;
      let read_ssao_normal = false;
      const _bind$24 = occ_pass.reads;
      const _bind$25 = _bind$24.len;
      const _bind$26 = _bind$24.buf;
      let _tmp$8 = 0;
      while (true) {
        const _ = _tmp$8;
        if (_ < _bind$25) {
          const rid = _bind$26[_];
          const _bind$27 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
          if (_bind$27 === undefined) {
          } else {
            const _Some = _bind$27;
            const _h = _Some;
            if (_h.sample_count > 1 || _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__)) {
              ssao_single_sample_replay = false;
              const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError20MsaaDepthBlitRefused(occ_pass.pass_id, rid, "SSAO occlusion cannot sample opaque MSAA depth attachment");
              const _p$2 = kernel_diag.val;
              if (_p$2 === undefined) {
                kernel_diag.val = _p;
              }
            }
            const _bind$28 = _h.role;
            switch (_bind$28.$tag) {
              case 5: {
                read_ssao_depth = true;
                break;
              }
              case 6: {
                read_ssao_normal = true;
                break;
              }
              default: {
                ssao_single_sample_replay = false;
                const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource(occ_pass.pass_id, rid, "SSAO occlusion read handle is not single-sample replay depth/normal");
                const _p$2 = kernel_diag.val;
                if (_p$2 === undefined) {
                  kernel_diag.val = _p;
                }
              }
            }
          }
          _tmp$8 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (!read_ssao_depth || !read_ssao_normal) {
        ssao_single_sample_replay = false;
        const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource(occ_pass.pass_id, -1, "SSAO occlusion requires both single-sample replay depth and view-normal inputs");
        const _p$2 = kernel_diag.val;
        if (_p$2 === undefined) {
          kernel_diag.val = _p;
        }
      }
      if (idx_opaque >= 0) {
        const _bind$27 = plan.passes;
        const _bind$28 = idx_opaque;
        if (_bind$28 < 0 || _bind$28 >= _bind$27.len) {
          $panic();
        }
        const opaque_pass = _bind$27.buf[_bind$28];
        const _bind$29 = opaque_pass.reads;
        const _bind$30 = _bind$29.len;
        const _bind$31 = _bind$29.buf;
        let _tmp$9 = 0;
        while (true) {
          const _ = _tmp$9;
          if (_ < _bind$30) {
            const rid = _bind$31[_];
            const _bind$32 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
            if (_bind$32 === undefined) {
            } else {
              const _Some = _bind$32;
              const _h = _Some;
              if (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion__) && !opaque_pass.ssao_indirect_only) {
                ssao_single_sample_replay = false;
                const _p = new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidSsaoSource(opaque_pass.pass_id, rid, "opaque shader must apply SSAO exclusively to its indirect term");
                const _p$2 = kernel_diag.val;
                if (_p$2 === undefined) {
                  kernel_diag.val = _p;
                }
              }
            }
            _tmp$9 = _ + 1 | 0;
            continue;
          } else {
            break;
          }
        }
      }
    }
  }
  const kernel_admitted = _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(profile_supported, plan.target_generation, effective_handle_target_gen, plan.profile.msaa_enabled, has_final_resolve, keeps_msaa_depth, ssao_present, ssao_single_sample_replay, idx_opaque, idx_opaque_snap, idx_foreground, idx_final_resolve, first_post_idx, producers_compatible, acyclic, distinct_write_attachments, has_rw_feedback);
  if (!kernel_admitted) {
    const _bind$14 = kernel_diag.val;
    if (_bind$14 === undefined) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4394;
    } else {
      const _Some = _bind$14;
      const _err = _Some;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_err);
    }
  }
  const _bind$14 = _M0FP39hoskinson9jenevelle10v5__postfx22resolve__unit15__roles(plan);
  if (_bind$14.$tag === 0) {
    const _Err = _bind$14;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
  }
  if (bloom_indices.len > 0) {
    if (!plan.bloom_profile.enabled) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4396;
    }
    const _bind$15 = _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__config(plan.bloom_profile);
    if (_bind$15.$tag === 0) {
      const _Err = _bind$15;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
    }
    if (!plan.profile.hdr_enabled) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4398;
    }
    let last_down = -1;
    let first_up = -1;
    let comp_idx = -1;
    const _bind$16 = bloom_indices.len;
    const _bind$17 = bloom_indices.buf;
    let _tmp$6 = 0;
    while (true) {
      const _ = _tmp$6;
      if (_ < _bind$16) {
        const bi = _bind$17[_];
        const _bind$18 = plan.passes;
        if (bi < 0 || bi >= _bind$18.len) {
          $panic();
        }
        const bp = _bind$18.buf[bi];
        if (bi > idx_tonemap) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard(bp.pass_id, "bloom pass ordered after tone mapping"));
        }
        const _bind$19 = bp.reads;
        const _bind$20 = _bind$19.len;
        const _bind$21 = _bind$19.buf;
        let _tmp$7 = 0;
        while (true) {
          const _$2 = _tmp$7;
          if (_$2 < _bind$20) {
            const rid = _bind$21[_$2];
            const _bind$22 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
            if (_bind$22 === undefined) {
            } else {
              const _Some = _bind$22;
              const _h = _Some;
              if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx11ColorDomainE(_h.color_domain, 0)) {
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError23BloomAfterToneMapHazard(bp.pass_id, "bloom pass must sample scene-linear HDR domain before tone mapping"));
              }
            }
            _tmp$7 = _$2 + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        const _bind$22 = bp.kind;
        switch (_bind$22.$tag) {
          case 8: {
            last_down = bi;
            break;
          }
          case 9: {
            if (first_up < 0) {
              first_up = bi;
            }
            break;
          }
          case 10: {
            comp_idx = bi;
            break;
          }
        }
        _tmp$6 = _ + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    if (last_down >= 0 && (first_up >= 0 && !(last_down < first_up))) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4400;
    }
    if (comp_idx >= 0 && (first_up >= 0 && !(first_up < comp_idx))) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4402;
    }
  } else {
    if (plan.bloom_profile.enabled && !plan.bloom_profile.evaluated_pre_tonemap) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4404;
    }
  }
  const _bind$15 = _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__config(plan.tone_map_profile);
  if (_bind$15.$tag === 0) {
    const _Err = _bind$15;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
  }
  if (idx_sdr_aa >= 0) {
    if (!(idx_tonemap < idx_sdr_aa && idx_sdr_aa < idx_present)) {
      const _bind$16 = plan.passes;
      const _bind$17 = idx_sdr_aa;
      if (_bind$17 < 0 || _bind$17 >= _bind$16.len) {
        $panic();
      }
      const _bind$18 = plan.passes;
      const _bind$19 = idx_tonemap;
      if (_bind$19 < 0 || _bind$19 >= _bind$18.len) {
        $panic();
      }
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation(_bind$16.buf[_bind$17].pass_id, _bind$18.buf[_bind$19].pass_id, "optional SDR AA must execute after tone mapping and before sRGB presentation"));
    }
  }
  if (idx_present !== (plan.passes.len - 1 | 0)) {
    const _bind$16 = plan.passes;
    const _bind$17 = idx_present;
    if (_bind$17 < 0 || _bind$17 >= _bind$16.len) {
      $panic();
    }
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError18PassOrderViolation(_bind$16.buf[_bind$17].pass_id, "all_post_passes", "sRGB presentation must be the final pass in the graph"));
  }
  const _bind$16 = plan.passes;
  const _bind$17 = idx_present;
  if (_bind$17 < 0 || _bind$17 >= _bind$16.len) {
    $panic();
  }
  const present_pass = _bind$16.buf[_bind$17];
  if (present_pass.writes.len !== 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25MissingSrgbEncodingHazard(plan.output_encoding.target_format));
  }
  const _tmp$6 = plan.handles;
  const _bind$18 = present_pass.writes;
  if (0 >= _bind$18.len) {
    $panic();
  }
  const _bind$19 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(_tmp$6, _bind$18.buf[0]);
  let present_target_fmt;
  if (_bind$19 === undefined) {
    present_target_fmt = plan.output_encoding.target_format;
  } else {
    const _Some = _bind$19;
    const _h = _Some;
    present_target_fmt = _h.format;
  }
  const hw_srgb = _M0MP39hoskinson9jenevelle10v5__postfx16AttachmentFormat17is__srgb__encoded(present_target_fmt) ? 1 : 0;
  const sw_srgb = plan.output_encoding.shader_encodes_srgb ? 1 : 0;
  const actual_srgb_encodes = hw_srgb + sw_srgb | 0;
  if (actual_srgb_encodes > 1 || plan.output_encoding.srgb_encode_count > 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError24DoubleSrgbEncodingHazard(present_target_fmt));
  }
  if (actual_srgb_encodes === 0 || plan.output_encoding.srgb_encode_count === 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError25MissingSrgbEncodingHazard(present_target_fmt));
  }
  const _bind$20 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(plan.optional_decisions, 0);
  let ssao_dec;
  if (_bind$20 === undefined) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4406;
  } else {
    const _Some = _bind$20;
    ssao_dec = _Some;
  }
  if (ssao_dec.reason_code === "") {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4408;
  }
  if (_M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(ssao_dec.state, 0)) {
    if (!probe.single_sample_depth_sampling || !probe.depth_attachment_complete) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4410;
    }
    if (idx_ssao_replay < 0 || idx_ssao_occ < 0) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4412;
    }
  } else {
    if (idx_ssao_replay >= 0 || idx_ssao_occ >= 0) {
      return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4414;
    }
    const _bind$21 = plan.passes;
    const _bind$22 = _bind$21.len;
    const _bind$23 = _bind$21.buf;
    let _tmp$7 = 0;
    while (true) {
      const _ = _tmp$7;
      if (_ < _bind$22) {
        const pass = _bind$23[_];
        const _bind$24 = pass.reads;
        const _bind$25 = _bind$24.len;
        const _bind$26 = _bind$24.buf;
        let _tmp$8 = 0;
        while (true) {
          const _$2 = _tmp$8;
          if (_$2 < _bind$25) {
            const rid = _bind$26[_$2];
            const _bind$27 = _M0FP39hoskinson9jenevelle10v5__postfx12find__handle(plan.handles, rid);
            if (_bind$27 === undefined) {
            } else {
              const _Some = _bind$27;
              const _h = _Some;
              if (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion__) || (_M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth__) || _M0IP39hoskinson9jenevelle10v5__postfx14AttachmentRolePB2Eq5equal(_h.role, _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal__))) {
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError27DisabledOptionalPassSampled(pass.pass_id, 0, rid));
              }
            }
            _tmp$8 = _$2 + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        _tmp$7 = _ + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  const _bind$21 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(plan.optional_decisions, 1);
  let aa_dec;
  if (_bind$21 === undefined) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4416;
  } else {
    const _Some = _bind$21;
    aa_dec = _Some;
  }
  if (aa_dec.reason_code === "") {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4418;
  }
  if (_M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(aa_dec.state, 0) && idx_sdr_aa < 0) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4420;
  }
  if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx17OptionalPassStateE(aa_dec.state, 0) && idx_sdr_aa >= 0) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4422;
  }
  const _bind$22 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(plan.optional_decisions, 2);
  let bloom_dec;
  if (_bind$22 === undefined) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4424;
  } else {
    const _Some = _bind$22;
    bloom_dec = _Some;
  }
  if (bloom_dec.reason_code === "") {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4426;
  }
  if (_M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(bloom_dec.state, 0) && bloom_indices.len === 0) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4428;
  }
  if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx17OptionalPassStateE(bloom_dec.state, 0) && bloom_indices.len > 0) {
    return _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__planN6constrS4430;
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummaryRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx25PostGraphAdmissionSummary(true, true, true, true, true, true, true, true, true, true, true, true, true, true, plan.passes.len, plan.handles.len));
}
function _M0FP39hoskinson9jenevelle10v5__postfx35default__webgpu__hdr__probe_2einner(sample_count, single_sample_depth_sampling, reduced_feature_profile, presentation_format) {
  const counts = sample_count > 1 ? new _M0TPB5ArrayGiE([1, sample_count], 2) : new _M0TPB5ArrayGiE([1], 1);
  return new _M0TP39hoskinson9jenevelle10v5__postfx22BackendCapabilityProbe(0, new _M0TP39hoskinson9jenevelle10v5__postfx21FormatCapabilityProbe(0, true, true, true, true, true, true, true, counts), new _M0TP39hoskinson9jenevelle10v5__postfx21FormatCapabilityProbe(3, false, true, true, true, true, true, true, counts), single_sample_depth_sampling, true, 4, presentation_format, reduced_feature_profile, true);
}
function _M0FP39hoskinson9jenevelle10v5__postfx27default__webgpu__hdr__probe(sample_count$46$opt, single_sample_depth_sampling$46$opt, reduced_feature_profile$46$opt, presentation_format$46$opt) {
  let sample_count;
  if (sample_count$46$opt === undefined) {
    sample_count = 4;
  } else {
    const _Some = sample_count$46$opt;
    sample_count = _Some;
  }
  const single_sample_depth_sampling = single_sample_depth_sampling$46$opt === -1 ? true : single_sample_depth_sampling$46$opt;
  const reduced_feature_profile = reduced_feature_profile$46$opt === -1 ? false : reduced_feature_profile$46$opt;
  let presentation_format;
  if (presentation_format$46$opt === undefined) {
    presentation_format = 6;
  } else {
    const _Some = presentation_format$46$opt;
    presentation_format = _Some;
  }
  return _M0FP39hoskinson9jenevelle10v5__postfx35default__webgpu__hdr__probe_2einner(sample_count, single_sample_depth_sampling, reduced_feature_profile, presentation_format);
}
function _M0FP39hoskinson9jenevelle10v5__postfx35default__webgl2__hdr__probe_2einner(sample_count, single_sample_depth_sampling, reduced_feature_profile, presentation_format) {
  const counts = sample_count > 1 ? new _M0TPB5ArrayGiE([1, sample_count], 2) : new _M0TPB5ArrayGiE([1], 1);
  return new _M0TP39hoskinson9jenevelle10v5__postfx22BackendCapabilityProbe(1, new _M0TP39hoskinson9jenevelle10v5__postfx21FormatCapabilityProbe(1, true, true, true, true, true, true, true, counts), new _M0TP39hoskinson9jenevelle10v5__postfx21FormatCapabilityProbe(3, false, true, true, true, true, true, true, counts), single_sample_depth_sampling, true, 4, presentation_format, reduced_feature_profile, true);
}
function _M0FP39hoskinson9jenevelle10v5__postfx27default__webgl2__hdr__probe(sample_count$46$opt, single_sample_depth_sampling$46$opt, reduced_feature_profile$46$opt, presentation_format$46$opt) {
  let sample_count;
  if (sample_count$46$opt === undefined) {
    sample_count = 4;
  } else {
    const _Some = sample_count$46$opt;
    sample_count = _Some;
  }
  const single_sample_depth_sampling = single_sample_depth_sampling$46$opt === -1 ? true : single_sample_depth_sampling$46$opt;
  const reduced_feature_profile = reduced_feature_profile$46$opt === -1 ? false : reduced_feature_profile$46$opt;
  let presentation_format;
  if (presentation_format$46$opt === undefined) {
    presentation_format = 7;
  } else {
    const _Some = presentation_format$46$opt;
    presentation_format = _Some;
  }
  return _M0FP39hoskinson9jenevelle10v5__postfx35default__webgl2__hdr__probe_2einner(sample_count, single_sample_depth_sampling, reduced_feature_profile, presentation_format);
}
function _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallback(probe, rg11b10_probe, requested_sample_count) {
  if (requested_sample_count < 1) {
    return _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4796;
  }
  const _bind = probe.backend;
  let depth_format;
  if (_bind === 0) {
    depth_format = 8;
  } else {
    depth_format = 10;
  }
  if (!_M0MP39hoskinson9jenevelle10v5__postfx16AttachmentFormat29is__compatible__with__backend(probe.presentation_format, probe.backend)) {
    return _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4798;
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(probe, requested_sample_count);
  const _hdr_ok = _bind$2._0;
  const _hdr_reasons = _bind$2._1;
  if (_hdr_ok) {
    let kind;
    if (_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(probe.hdr_probe.format, 2)) {
      kind = 2;
    } else {
      const _bind$3 = probe.backend;
      if (_bind$3 === 0) {
        kind = 0;
      } else {
        kind = 1;
      }
    }
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(kind, probe.backend, probe.hdr_probe.format, depth_format, probe.presentation_format, requested_sample_count, true, requested_sample_count > 1, !probe.hdr_probe.linear_filtering_supported, new _M0TPB5ArrayGsE([], 0), new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([], 0), false));
  }
  if (requested_sample_count > 1) {
    const _bind$3 = _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(probe, 1);
    const _hdr_1x_ok = _bind$3._0;
    if (_hdr_1x_ok) {
      let kind;
      if (_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(probe.hdr_probe.format, 2)) {
        kind = 2;
      } else {
        const _bind$4 = probe.backend;
        if (_bind$4 === 0) {
          kind = 0;
        } else {
          kind = 1;
        }
      }
      const degraded = _M0MPC15array5Array4copyGsE(_hdr_reasons);
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(degraded, "msaa_downgraded_to_1x");
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(kind, probe.backend, probe.hdr_probe.format, depth_format, probe.presentation_format, 1, true, false, !probe.hdr_probe.linear_filtering_supported, degraded, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([], 0), false));
    }
  }
  if (rg11b10_probe === undefined) {
  } else {
    const _Some = rg11b10_probe;
    const _rg_probe = _Some;
    const alt_backend_probe = new _M0TP39hoskinson9jenevelle10v5__postfx22BackendCapabilityProbe(probe.backend, _rg_probe, probe.ldr_probe, probe.single_sample_depth_sampling, probe.depth_attachment_complete, probe.max_pass_descriptor_textures, probe.presentation_format, probe.reduced_feature_profile, probe.has_visible_checkpoint);
    const _bind$3 = _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(alt_backend_probe, requested_sample_count);
    const _rg_ok = _bind$3._0;
    if (_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(_rg_probe.format, 2) && _rg_ok) {
      const reasons = _M0MPC15array5Array4copyGsE(_hdr_reasons);
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "fallback_to_rg11b10ufloat_hdr");
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(2, probe.backend, 2, depth_format, probe.presentation_format, requested_sample_count, true, requested_sample_count > 1, !_rg_probe.linear_filtering_supported, reasons, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([], 0), false));
    }
    if (_M0IP39hoskinson9jenevelle10v5__postfx16AttachmentFormatPB2Eq5equal(_rg_probe.format, 2) && requested_sample_count > 1) {
      const _bind$4 = _M0FP39hoskinson9jenevelle10v5__postfx22probe__hdr__admissible(alt_backend_probe, 1);
      const _rg_1x_ok = _bind$4._0;
      if (_rg_1x_ok) {
        const reasons = _M0MPC15array5Array4copyGsE(_hdr_reasons);
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "fallback_to_rg11b10ufloat_hdr_1x");
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(2, probe.backend, 2, depth_format, probe.presentation_format, 1, true, false, !_rg_probe.linear_filtering_supported, reasons, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([], 0), false));
      }
    }
  }
  const lp = probe.ldr_probe;
  const ldr_sample_count = _M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(lp.supported_sample_counts, requested_sample_count) && (requested_sample_count === 1 || lp.msaa_resolve_supported) ? requested_sample_count : _M0FP39hoskinson9jenevelle10v5__postfx20int__array__contains(lp.supported_sample_counts, 1) ? 1 : 0;
  if (lp.texture_format_supported && (lp.color_renderable && (lp.blending_supported && (lp.framebuffer_complete && (probe.depth_attachment_complete && ldr_sample_count >= 1))))) {
    const reasons = _M0MPC15array5Array4copyGsE(_hdr_reasons);
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "degraded_to_ldr_profile");
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(3, probe.backend, lp.format, depth_format, probe.presentation_format, ldr_sample_count, false, ldr_sample_count > 1, !lp.linear_filtering_supported, reasons, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([2], 1), false));
  }
  if (probe.has_visible_checkpoint) {
    const reasons = _M0MPC15array5Array4copyGsE(_hdr_reasons);
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "ldr_profile_unavailable");
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(reasons, "preserved_visible_checkpoint");
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx13TargetProfileRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__postfx13TargetProfile(4, probe.backend, lp.format, depth_format, probe.presentation_format, 1, false, false, false, reasons, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16OptionalPassKindE([2, 0, 1], 3), true));
  }
  return _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallbackN6constrS4800;
}
function _M0FP39hoskinson9jenevelle10v5__postfx23select__target__profile(probe, requested_sample_count) {
  return _M0FP39hoskinson9jenevelle10v5__postfx39select__target__profile__with__fallback(probe, undefined, requested_sample_count);
}
function _M0FP39hoskinson9jenevelle10v5__postfx22plan__optional__passes(probe, profile, req) {
  const decisions = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx20OptionalPassDecisionE([], 0);
  const ssao_decision = !req.ssao_requested ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, false, 1, "not_requested", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0)) : _M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(profile.kind, 4) ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, true, 2, "static_checkpoint_fallback", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0)) : probe.reduced_feature_profile ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, true, 2, "reduced_feature_profile", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0)) : !probe.single_sample_depth_sampling ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, true, 3, "missing_single_sample_depth_sampling", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0)) : !probe.depth_attachment_complete ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, true, 3, "depth_attachment_incomplete", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0)) : new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(0, true, 0, "admitted_single_sample_replay_unit15_opaque_only", new _M0TPB5ArrayGsE(["single_sample_depth_sampling", "depth_attachment_complete"], 2), new _M0TPB5ArrayGiE([], 0));
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(decisions, ssao_decision);
  const bloom_decision = !req.bloom_profile.enabled ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(2, false, 1, "not_requested", new _M0TPB5ArrayGsE(["hdr_target_profile"], 1), new _M0TPB5ArrayGiE([], 0)) : _M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(profile.kind, 4) ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(2, true, 2, "static_checkpoint_fallback", new _M0TPB5ArrayGsE(["hdr_target_profile"], 1), new _M0TPB5ArrayGiE([], 0)) : probe.reduced_feature_profile ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(2, true, 2, "reduced_feature_profile", new _M0TPB5ArrayGsE(["hdr_target_profile"], 1), new _M0TPB5ArrayGiE([], 0)) : !profile.hdr_enabled ? new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(2, true, 3, "hdr_unavailable_ldr_degraded", new _M0TPB5ArrayGsE(["hdr_target_profile"], 1), new _M0TPB5ArrayGiE([], 0)) : new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(2, true, 0, "admitted_scene_linear_hdr", new _M0TPB5ArrayGsE(["hdr_target_profile"], 1), new _M0TPB5ArrayGiE([], 0));
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(decisions, bloom_decision);
  const aa_requested = _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__postfx11SdrAaMethodE(req.sdr_aa_method, 0);
  let aa_decision;
  if (!aa_requested) {
    aa_decision = new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(1, false, 1, "not_requested", new _M0TPB5ArrayGsE(["sdr_post_target"], 1), new _M0TPB5ArrayGiE([], 0));
  } else {
    if (_M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(profile.kind, 4)) {
      aa_decision = new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(1, true, 2, "static_checkpoint_fallback", new _M0TPB5ArrayGsE(["sdr_post_target"], 1), new _M0TPB5ArrayGiE([], 0));
    } else {
      if (probe.reduced_feature_profile) {
        aa_decision = new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(1, true, 2, "reduced_feature_profile", new _M0TPB5ArrayGsE(["sdr_post_target"], 1), new _M0TPB5ArrayGiE([], 0));
      } else {
        const _bind = req.sdr_aa_method;
        let reason;
        switch (_bind) {
          case 2: {
            reason = "admitted_sdr_smaa";
            break;
          }
          case 1: {
            reason = "admitted_sdr_fxaa";
            break;
          }
          default: {
            reason = "not_requested";
          }
        }
        aa_decision = new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(1, true, 0, reason, new _M0TPB5ArrayGsE(["sdr_post_target"], 1), new _M0TPB5ArrayGiE([], 0));
      }
    }
  }
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(decisions, aa_decision);
  return decisions;
}
function _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, name, role, format, color_domain, sample_count, w, h, is_external_upstream) {
  const next_id = _env._2;
  const handles = _env._1;
  const req = _env._0;
  const id = next_id.val;
  next_id.val = next_id.val + 1 | 0;
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(handles, new _M0TP39hoskinson9jenevelle10v5__postfx16AttachmentHandle(id, name, role, format, color_domain, sample_count, w, h, req.device_generation, req.target_generation, 1, is_external_upstream));
  return id;
}
function _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__plan(probe, req) {
  if (req.width <= 0 || req.height <= 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidDimensions(req.width, req.height));
  }
  if (req.device_generation < 1 || req.target_generation < 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__postfx14PostGraphError17InvalidGeneration(req.device_generation, req.target_generation));
  }
  const _bind = _M0FP39hoskinson9jenevelle10v5__postfx25validate__tonemap__config(req.tone_map_profile);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__postfx23select__target__profile(probe, req.requested_sample_count);
  let profile;
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    profile = _Ok._0;
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
  }
  const raw_decisions = _M0FP39hoskinson9jenevelle10v5__postfx22plan__optional__passes(probe, profile, req);
  const _bind$3 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(raw_decisions, 0);
  let ssao_enabled;
  if (_bind$3 === undefined) {
    ssao_enabled = false;
  } else {
    const _Some = _bind$3;
    const _d = _Some;
    ssao_enabled = _M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(_d.state, 0);
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(raw_decisions, 2);
  let bloom_enabled;
  if (_bind$4 === undefined) {
    bloom_enabled = false;
  } else {
    const _Some = _bind$4;
    const _d = _Some;
    bloom_enabled = _M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(_d.state, 0);
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle10v5__postfx24find__optional__decision(raw_decisions, 1);
  let aa_enabled;
  if (_bind$5 === undefined) {
    aa_enabled = false;
  } else {
    const _Some = _bind$5;
    const _d = _Some;
    aa_enabled = _M0IP39hoskinson9jenevelle10v5__postfx17OptionalPassStatePB2Eq5equal(_d.state, 0);
  }
  const _bind$6 = req.bloom_profile.threshold_linear;
  const _bind$7 = req.bloom_profile.intensity;
  const _bind$8 = req.bloom_profile.mip_levels;
  const _bind$9 = req.bloom_profile.separable_axis_order;
  const _bind$10 = req.bloom_profile.evaluated_pre_tonemap;
  const _bind$11 = req.bloom_profile.transparent_aware_composite;
  const effective_bloom = new _M0TP39hoskinson9jenevelle10v5__postfx12BloomProfile(bloom_enabled, _bind$6, _bind$7, _bind$8, _bind$9, _bind$10, _bind$11);
  if (bloom_enabled) {
    const _bind$12 = _M0FP39hoskinson9jenevelle10v5__postfx23validate__bloom__config(effective_bloom);
    if (_bind$12.$tag === 0) {
      const _Err = _bind$12;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
    }
  }
  const output_encoding = _M0MP39hoskinson9jenevelle10v5__postfx21OutputEncodingProfile19for__target__format(profile.presentation_format);
  if (_M0IP39hoskinson9jenevelle10v5__postfx17TargetProfileKindPB2Eq5equal(profile.kind, 4)) {
    const plan = new _M0TP39hoskinson9jenevelle10v5__postfx8PostPlan("jenevelle.v5.postfx/1", probe.backend, profile, req.width, req.height, req.device_generation, req.target_generation, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16AttachmentHandleE([], 0), new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx12PostPassNodeE([], 0), raw_decisions, effective_bloom, req.tone_map_profile, output_encoding);
    const _bind$12 = _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__plan(plan, probe);
    if (_bind$12.$tag === 1) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(plan);
    } else {
      const _Err = _bind$12;
      const _e = _Err._0;
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
    }
  }
  const handles = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx16AttachmentHandleE([], 0);
  const passes = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx12PostPassNodeE([], 0);
  const next_id = new _M0TPB8MutLocalGiE(1);
  const _env = { _0: req, _1: handles, _2: next_id };
  const color_domain = profile.hdr_enabled ? 0 : 1;
  const ibl_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "ibl_environment", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14IblEnvironment__, profile.color_format, color_domain, 1, req.width, req.height, true);
  const shadow_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "shadow_depth_array", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16ShadowDepthArray__, profile.depth_format, 3, 1, req.width, req.height, true);
  let ssao_depth_id = 0;
  let ssao_normal_id = 0;
  let ssao_occ_id = 0;
  if (ssao_enabled) {
    ssao_depth_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "ssao_replay_depth", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole15SsaoReplayDepth__, profile.depth_format, 3, 1, req.width, req.height, false);
    ssao_normal_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "ssao_replay_view_normal", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole20SsaoReplayViewNormal__, 12, 4, 1, req.width, req.height, false);
    ssao_occ_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "ssao_occlusion", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13SsaoOcclusion__, 11, 5, 1, req.width, req.height, false);
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("ssao_input_replay", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind15SsaoInputReplay__, new _M0TPB5ArrayGiE([], 0), new _M0TPB5ArrayGiE([ssao_depth_id, ssao_normal_id], 2), undefined, undefined, false, false, true, true, false, false, false, 0));
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("ssao_occlusion", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind13SsaoOcclusion__, new _M0TPB5ArrayGiE([ssao_depth_id, ssao_normal_id], 2), new _M0TPB5ArrayGiE([ssao_occ_id], 1), undefined, undefined, false, false, false, false, false, false, false, 2));
  }
  const scene_color_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "scene_color", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneColor__, profile.color_format, color_domain, profile.sample_count, req.width, req.height, false);
  const scene_depth_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "scene_depth", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole10SceneDepth__, profile.depth_format, 3, profile.sample_count, req.width, req.height, false);
  const opaque_snapshot_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "opaque_snapshot", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14OpaqueSnapshot__, profile.color_format, color_domain, 1, req.width, req.height, false);
  const final_hdr_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "final_resolved_color", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18FinalResolvedColor__, profile.color_format, color_domain, 1, req.width, req.height, false);
  const opaque_reads = new _M0TPB5ArrayGiE([ibl_id, shadow_id], 2);
  if (ssao_enabled) {
    _M0MPC15array5Array4pushGiE(opaque_reads, ssao_occ_id);
  }
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("opaque_masked_scene", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17OpaqueMaskedScene__, opaque_reads, new _M0TPB5ArrayGiE([scene_color_id, scene_depth_id], 2), undefined, undefined, profile.msaa_enabled, profile.msaa_enabled, true, true, false, false, true, opaque_reads.len));
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("opaque_snapshot_resolve", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind21OpaqueSnapshotResolve__, new _M0TPB5ArrayGiE([scene_color_id], 1), new _M0TPB5ArrayGiE([opaque_snapshot_id], 1), scene_color_id, opaque_snapshot_id, true, true, false, false, false, false, false, 1));
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("foreground_transmissive_transparent", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind33ForegroundTransmissiveTransparent__, new _M0TPB5ArrayGiE([opaque_snapshot_id, ibl_id, shadow_id], 3), new _M0TPB5ArrayGiE([scene_color_id, scene_depth_id], 2), undefined, undefined, true, true, true, false, true, false, false, 3));
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("final_color_resolve", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind17FinalColorResolve__, new _M0TPB5ArrayGiE([scene_color_id], 1), new _M0TPB5ArrayGiE([final_hdr_id], 1), scene_color_id, final_hdr_id, false, false, false, false, false, false, false, 1));
  let tonemap_input_id = final_hdr_id;
  const bloom_bound_handles = new _M0TPB5ArrayGiE([], 0);
  if (bloom_enabled) {
    const down_ids = new _M0TPB5ArrayGiE([], 0);
    let prev_id = final_hdr_id;
    let _tmp = 0;
    while (true) {
      const lvl = _tmp;
      if (lvl < _bind$8) {
        const mw = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(req.width, lvl);
        const mh = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(req.height, lvl);
        const did = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, `bloom_down_${_M0MPC13int3Int18to__string_2einner(lvl, 10)}`, new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18BloomDownsampleMip(lvl), profile.color_format, 0, 1, mw, mh, false);
        _M0MPC15array5Array4pushGiE(down_ids, did);
        _M0MPC15array5Array4pushGiE(bloom_bound_handles, did);
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode(`bloom_downsample_${_M0MPC13int3Int18to__string_2einner(lvl, 10)}`, new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind24LinearHdrBloomDownsample(lvl), new _M0TPB5ArrayGiE([prev_id], 1), new _M0TPB5ArrayGiE([did], 1), undefined, undefined, false, false, false, false, false, false, false, 1));
        prev_id = did;
        _tmp = lvl + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _bind$12 = _bind$8 - 1 | 0;
    if (_bind$12 < 0 || _bind$12 >= down_ids.len) {
      $panic();
    }
    let up_prev_id = down_ids.buf[_bind$12];
    let _tmp$2 = _bind$8 - 1 | 0;
    while (true) {
      const step = _tmp$2;
      if (step >= 0) {
        const mw = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(req.width, step);
        const mh = _M0FP39hoskinson9jenevelle10v5__postfx15bloom__mip__dim(req.height, step);
        const uid = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, `bloom_up_${_M0MPC13int3Int18to__string_2einner(step, 10)}`, new _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole16BloomUpsampleMip(step), profile.color_format, 0, 1, mw, mh, false);
        _M0MPC15array5Array4pushGiE(bloom_bound_handles, uid);
        let up_reads;
        if (step === (_bind$8 - 1 | 0)) {
          up_reads = new _M0TPB5ArrayGiE([up_prev_id], 1);
        } else {
          const _tmp$3 = up_prev_id;
          if (step < 0 || step >= down_ids.len) {
            $panic();
          }
          up_reads = new _M0TPB5ArrayGiE([_tmp$3, down_ids.buf[step]], 2);
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode(`bloom_upsample_${_M0MPC13int3Int18to__string_2einner(step, 10)}`, new _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind22LinearHdrBloomUpsample(step), up_reads, new _M0TPB5ArrayGiE([uid], 1), undefined, undefined, false, false, false, false, false, false, false, up_reads.len));
        up_prev_id = uid;
        _tmp$2 = step - 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const bloom_comp_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "bloom_composite", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14BloomComposite__, profile.color_format, 0, 1, req.width, req.height, false);
    _M0MPC15array5Array4pushGiE(bloom_bound_handles, bloom_comp_id);
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("bloom_composite", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23LinearHdrBloomComposite__, new _M0TPB5ArrayGiE([final_hdr_id, up_prev_id], 2), new _M0TPB5ArrayGiE([bloom_comp_id], 1), undefined, undefined, false, false, false, false, false, false, false, 2));
    tonemap_input_id = bloom_comp_id;
  }
  const tonemapped_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "tone_mapped_sdr", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole13ToneMappedSdr__, 3, 1, 1, req.width, req.height, false);
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("tone_mapping", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind11ToneMapping__, new _M0TPB5ArrayGiE([tonemap_input_id], 1), new _M0TPB5ArrayGiE([tonemapped_id], 1), undefined, undefined, false, false, false, false, false, false, false, 1));
  let present_input_id = tonemapped_id;
  const aa_bound_handles = new _M0TPB5ArrayGiE([], 0);
  if (aa_enabled) {
    const aa_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "sdr_anti_aliased", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole14SdrAntiAliased__, 3, 1, 1, req.width, req.height, false);
    _M0MPC15array5Array4pushGiE(aa_bound_handles, aa_id);
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("sdr_anti_aliasing", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind23OptionalSdrAntiAliasing__, new _M0TPB5ArrayGiE([tonemapped_id], 1), new _M0TPB5ArrayGiE([aa_id], 1), undefined, undefined, false, false, false, false, false, false, false, 1));
    present_input_id = aa_id;
  }
  const present_id = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__planN5allocS4841(_env, "presentation_target", _M0DTP39hoskinson9jenevelle10v5__postfx14AttachmentRole18PresentationTarget__, profile.presentation_format, 2, 1, req.width, req.height, false);
  _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(passes, new _M0TP39hoskinson9jenevelle10v5__postfx12PostPassNode("srgb_presentation", _M0DTP39hoskinson9jenevelle10v5__postfx12PostPassKind16SrgbPresentation__, new _M0TPB5ArrayGiE([present_input_id], 1), new _M0TPB5ArrayGiE([present_id], 1), undefined, undefined, false, false, false, false, false, false, false, 1));
  const bound_decisions = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx20OptionalPassDecisionE([], 0);
  const _bind$12 = raw_decisions.len;
  const _bind$13 = raw_decisions.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$12) {
      const d = _bind$13[_];
      const _bind$14 = d.pass_kind;
      switch (_bind$14) {
        case 0: {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(bound_decisions, new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(d.pass_kind, d.requested, d.state, d.reason_code, d.required_capabilities, ssao_enabled ? new _M0TPB5ArrayGiE([ssao_depth_id, ssao_normal_id, ssao_occ_id], 3) : new _M0TPB5ArrayGiE([], 0)));
          break;
        }
        case 2: {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(bound_decisions, new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(d.pass_kind, d.requested, d.state, d.reason_code, d.required_capabilities, bloom_bound_handles));
          break;
        }
        default: {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(bound_decisions, new _M0TP39hoskinson9jenevelle10v5__postfx20OptionalPassDecision(d.pass_kind, d.requested, d.state, d.reason_code, d.required_capabilities, aa_bound_handles));
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const plan = new _M0TP39hoskinson9jenevelle10v5__postfx8PostPlan("jenevelle.v5.postfx/1", probe.backend, profile, req.width, req.height, req.device_generation, req.target_generation, handles, passes, bound_decisions, effective_bloom, req.tone_map_profile, output_encoding);
  const _bind$14 = _M0FP39hoskinson9jenevelle10v5__postfx20validate__post__plan(plan, probe);
  if (_bind$14.$tag === 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE2Ok(plan);
  } else {
    const _Err = _bind$14;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__postfx8PostPlanRP39hoskinson9jenevelle10v5__postfx14PostGraphErrorE3Err(_e);
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits() {
  return new _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS4942, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS4943, undefined, "MAX_TEXTURE_IMAGE_UNITS is a WebGL2-only parameter unavailable in WebGPU");
}
function _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits() {
  return new _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(1, undefined, undefined, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limitsN6constrS4944, "maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage are WebGPU-only limits unavailable in WebGL2");
}
function _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limits(limits) {
  if (limits.null_reason.length === 0) {
    return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4946;
  }
  const _bind = limits.backend;
  if (_bind === 0) {
    const _bind$2 = limits.gl_max_texture_image_units;
    if (_bind$2 === undefined) {
    } else {
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4948;
    }
    _L: {
      const _bind$3 = limits.max_sampled_textures_per_shader_stage;
      const _bind$4 = limits.max_samplers_per_shader_stage;
      if (_bind$3 === undefined) {
        break _L;
      } else {
        const _Some = _bind$3;
        const _tex_lim = _Some;
        if (_bind$4 === undefined) {
          break _L;
        } else {
          const _Some$2 = _bind$4;
          const _samp_lim = _Some$2;
          if (_tex_lim < 16) {
            return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("maxSampledTexturesPerShaderStage", _tex_lim, 16));
          }
          if (_samp_lim < 16) {
            return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("maxSamplersPerShaderStage", _samp_lim, 16));
          }
          return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4952;
        }
      }
    }
    return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4950;
  } else {
    _L: {
      _L$2: {
        const _bind$2 = limits.max_sampled_textures_per_shader_stage;
        if (_bind$2 === undefined) {
          const _bind$3 = limits.max_samplers_per_shader_stage;
          if (_bind$3 === undefined) {
          } else {
            break _L$2;
          }
        } else {
          break _L$2;
        }
        break _L;
      }
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4954;
    }
    const _bind$2 = limits.gl_max_texture_image_units;
    if (_bind$2 === undefined) {
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4958;
    } else {
      const _Some = _bind$2;
      const _gl_lim = _Some;
      if (_gl_lim < 16) {
        return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("MAX_TEXTURE_IMAGE_UNITS", _gl_lim, 16));
      }
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS4956;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader18is__material__role(role) {
  switch (role) {
    case 0: {
      return true;
    }
    case 1: {
      return true;
    }
    case 2: {
      return true;
    }
    case 3: {
      return true;
    }
    case 4: {
      return true;
    }
    case 5: {
      return true;
    }
    case 6: {
      return true;
    }
    case 7: {
      return true;
    }
    case 8: {
      return true;
    }
    case 9: {
      return true;
    }
    case 10: {
      return true;
    }
    case 11: {
      return true;
    }
    case 12: {
      return true;
    }
    case 13: {
      return true;
    }
    case 14: {
      return true;
    }
    case 15: {
      return true;
    }
    case 16: {
      return true;
    }
    default: {
      return false;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader13is__ibl__role(role) {
  switch (role) {
    case 17: {
      return true;
    }
    case 18: {
      return true;
    }
    case 19: {
      return true;
    }
    default: {
      return false;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(unit_index, role, sampler_kind, srgb_rgb_only) {
  return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentUnitBinding(unit_index, unit_index, role, sampler_kind, srgb_rgb_only);
}
function _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(unit_index, role, sampler_kind$46$opt, srgb_rgb_only$46$opt) {
  let sampler_kind;
  if (sampler_kind$46$opt === undefined) {
    sampler_kind = 0;
  } else {
    const _Some = sampler_kind$46$opt;
    sampler_kind = _Some;
  }
  const srgb_rgb_only = srgb_rgb_only$46$opt === -1 ? false : srgb_rgb_only$46$opt;
  return _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(unit_index, role, sampler_kind, srgb_rgb_only);
}
function _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__plan(kind) {
  switch (kind) {
    case 0: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("unlit", 0, 1, 1, 0, 0, 0, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4989)], 1));
    }
    case 1: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("core_mr_ibl_shadow", 0, 5, 5, 3, 1, 0, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4990), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 1, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 4, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4991), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false)], 9));
    }
    case 2: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("core_mr_ibl_shadow_ssao", 0, 5, 5, 3, 1, 1, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4992), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 1, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 4, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4993), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(15, 21, undefined, -1)], 10));
    }
    case 3: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("clearcoat_sheen_ibl_shadow", 0, 10, 10, 3, 1, 0, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4994), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 1, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 4, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4995), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(5, 6, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(6, 7, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(7, 8, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(8, 9, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4996), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(9, 10, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false)], 14));
    }
    case 4: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("clearcoat_sheen_ibl_shadow_ssao", 0, 10, 10, 3, 1, 1, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4997), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 1, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 4, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4998), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(5, 6, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(6, 7, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(7, 8, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(8, 9, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS4999), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(9, 10, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(15, 21, undefined, -1)], 15));
    }
    case 5: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("mixed_clearcoat_sheen_transmission_ibl_shadow", 1, 12, 11, 3, 1, 0, 1, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5000), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 2, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5001), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 6, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(5, 7, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(6, 8, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(7, 9, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5002), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(8, 10, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(9, 15, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(10, 16, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(15, 22, undefined, -1)], 16));
    }
    case 6: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("extended_mixed_specular_transmission_ibl_shadow", 1, 14, 11, 3, 1, 0, 1, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5003), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 2, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5004), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 6, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(5, 7, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(6, 8, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(7, 11, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5005), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(8, 14, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5006), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(9, 15, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(10, 16, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(15, 22, undefined, -1)], 16));
    }
    case 7: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao", 0, 12, 11, 3, 1, 1, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 0, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5007), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 2, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 3, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 5, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5008), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(4, 6, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(5, 7, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(6, 8, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(7, 9, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5009), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(8, 10, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(9, 12, undefined, _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__planN6constrS5010), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(10, 13, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(11, 17, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(12, 18, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(13, 19, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader21unit__binding_2einner(14, 20, 1, false), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(15, 21, undefined, -1)], 16));
    }
    default: {
      return new _M0TP39hoskinson9jenevelle10v5__shader19FragmentVariantPlan("ssao_and_post_passes", 2, 0, 0, 0, 0, 0, 0, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader19FragmentUnitBindingE([_M0FP39hoskinson9jenevelle10v5__shader13unit__binding(0, 23, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(1, 23, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(2, 23, undefined, -1), _M0FP39hoskinson9jenevelle10v5__shader13unit__binding(3, 23, undefined, -1)], 4));
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__plan(plan, observed_limits) {
  const _bind = _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limits(observed_limits);
  let _bind$2;
  if (_bind.$tag === 1) {
    const _Ok = _bind;
    _bind$2 = _Ok._0;
  } else {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_e);
  }
  const _tex_limit = _bind$2._0;
  const _samp_limit = _bind$2._1;
  const count = plan.bindings.len;
  const _bind$3 = plan.pass_domain;
  if (_bind$3 === 2) {
    if (count > 4) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError26PostPassUnitBudgetExceeded(count, 4));
    }
  }
  if (count > _tex_limit) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21TextureBudgetExceeded(count, _tex_limit));
  }
  if (count > _samp_limit) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21SamplerBudgetExceeded(count, _samp_limit));
  }
  const seen_tex = $make_array_len_and_init(16, false);
  const seen_samp = $make_array_len_and_init(16, false);
  let max_tex_unit = -1;
  let max_samp_unit = -1;
  let mat_count = 0;
  let ibl_count = 0;
  let shadow_count = 0;
  let ssao_count = 0;
  let snapshot_count = 0;
  let unit_15_role = "unused";
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < count) {
      const _bind$4 = plan.bindings;
      if (i < 0 || i >= _bind$4.len) {
        $panic();
      }
      const b = _bind$4.buf[i];
      const _bind$5 = plan.pass_domain;
      let max_idx;
      if (_bind$5 === 2) {
        max_idx = 3;
      } else {
        max_idx = 15;
      }
      if (b.unit_index < 0 || b.unit_index > max_idx) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19UnitIndexOutOfRange("texture", b.unit_index, max_idx));
      }
      if (b.sampler_index < 0 || b.sampler_index > max_idx) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19UnitIndexOutOfRange("sampler", b.sampler_index, max_idx));
      }
      const _tmp$2 = b.unit_index;
      if (_tmp$2 >>> 0 < seen_tex.length ? seen_tex[_tmp$2] : $oob()) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateTextureUnit(b.unit_index));
      }
      const _tmp$3 = b.sampler_index;
      if (_tmp$3 >>> 0 < seen_samp.length ? seen_samp[_tmp$3] : $oob()) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateSamplerUnit(b.sampler_index));
      }
      const _tmp$4 = b.unit_index;
      if (_tmp$4 >>> 0 < seen_tex.length) {
        seen_tex[_tmp$4] = true;
      } else {
        $oob();
      }
      const _tmp$5 = b.sampler_index;
      if (_tmp$5 >>> 0 < seen_samp.length) {
        seen_samp[_tmp$5] = true;
      } else {
        $oob();
      }
      if (b.unit_index > max_tex_unit) {
        max_tex_unit = b.unit_index;
      }
      if (b.sampler_index > max_samp_unit) {
        max_samp_unit = b.sampler_index;
      }
      _L: {
        _L$2: {
          const _bind$6 = plan.pass_domain;
          switch (_bind$6) {
            case 2: {
              const _bind$7 = b.role;
              if (_bind$7 === 23) {
              } else {
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("non_post_in_post_pass", "PostInput on units 0..3", b.unit_index));
              }
              break;
            }
            case 0: {
              break _L$2;
            }
            default: {
              break _L$2;
            }
          }
          break _L;
        }
        if (_M0FP39hoskinson9jenevelle10v5__shader18is__material__role(b.role)) {
          if (b.unit_index < 0 || b.unit_index >= 11) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("material", "0..10", b.unit_index));
          }
          mat_count = mat_count + 1 | 0;
        } else {
          if (_M0FP39hoskinson9jenevelle10v5__shader13is__ibl__role(b.role)) {
            const _bind$6 = b.role;
            let exp_unit;
            switch (_bind$6) {
              case 17: {
                exp_unit = 11;
                break;
              }
              case 18: {
                exp_unit = 12;
                break;
              }
              default: {
                exp_unit = 13;
              }
            }
            if (b.unit_index !== exp_unit) {
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("ibl", _M0MPC13int3Int18to__string_2einner(exp_unit, 10), b.unit_index));
            }
            ibl_count = ibl_count + 1 | 0;
          } else {
            const _bind$6 = b.role;
            switch (_bind$6) {
              case 20: {
                if (b.unit_index !== 14) {
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("shadow_depth_array", "14", b.unit_index));
                }
                const _bind$7 = b.sampler_kind;
                if (_bind$7 === 1) {
                } else {
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ShadowSamplerMustBeComparison(b.unit_index));
                }
                shadow_count = shadow_count + 1 | 0;
                break;
              }
              case 21: {
                if (b.unit_index !== 15) {
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("ssao_result", "15", b.unit_index));
                }
                const _bind$8 = plan.pass_domain;
                if (_bind$8 === 0) {
                } else {
                  return _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5013;
                }
                ssao_count = ssao_count + 1 | 0;
                unit_15_role = "ssao_result";
                break;
              }
              case 22: {
                if (b.unit_index !== 15) {
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("opaque_snapshot", "15", b.unit_index));
                }
                const _bind$9 = plan.pass_domain;
                if (_bind$9 === 1) {
                } else {
                  return _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5015;
                }
                snapshot_count = snapshot_count + 1 | 0;
                unit_15_role = "opaque_snapshot";
                break;
              }
              case 23: {
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation("post_input_in_scene_pass", "PostOrSsao pass only", b.unit_index));
              }
            }
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (ssao_count > 0 && snapshot_count > 0) {
    return _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__planN6constrS5017;
  }
  if (mat_count !== plan.physical_material_units) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch("physical_material_units", plan.physical_material_units, mat_count));
  }
  if (ibl_count !== plan.ibl_units) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch("ibl_units", plan.ibl_units, ibl_count));
  }
  if (shadow_count !== plan.shadow_units) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch("shadow_units", plan.shadow_units, shadow_count));
  }
  if (ssao_count !== plan.ssao_units) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch("ssao_units", plan.ssao_units, ssao_count));
  }
  if (snapshot_count !== plan.opaque_snapshot_units) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch("opaque_snapshot_units", plan.opaque_snapshot_units, snapshot_count));
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__shader17UnitBudgetSummaryRP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__shader17UnitBudgetSummary(plan.variant_name, count, count, max_tex_unit, max_samp_unit, unit_15_role));
}
function _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsets() {
  return new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__shader20ReflectedFieldOffsetE([_M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5054, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5055, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5056, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5057, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5058, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5059, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5060, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5061, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5062, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5063, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5064, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5065, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5066, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5067, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5068, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsetsN6recordS5069], 16);
}
function _M0FP39hoskinson9jenevelle10v5__shader41canonical__reflected__abi__layout_2einner(observed_min_ubo_alignment) {
  return new _M0TP39hoskinson9jenevelle10v5__shader18ReflectedAbiLayout(256, 1, 0, 4, 48, 48, 14, 1, 1, 5, 80, 80, -1, _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsets(), observed_min_ubo_alignment);
}
function _M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abi(reflected, observed_min_ubo_alignment) {
  if (observed_min_ubo_alignment > 0 && !(observed_min_ubo_alignment > 0 && (observed_min_ubo_alignment & (observed_min_ubo_alignment - 1 | 0)) === 0)) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlignment(observed_min_ubo_alignment));
  }
  if (observed_min_ubo_alignment <= 0) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlignment(observed_min_ubo_alignment));
  }
  if (reflected.material_ubo_bytes !== 256) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch("material_ubo", 256, reflected.material_ubo_bytes));
  }
  if (reflected.material_ubo_wgsl_group !== 1 || reflected.material_ubo_wgsl_binding !== 0) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch("material_ubo_wgsl", "group(1) binding(0)", `group(${_M0MPC13int3Int18to__string_2einner(reflected.material_ubo_wgsl_group, 10)}) binding(${_M0MPC13int3Int18to__string_2einner(reflected.material_ubo_wgsl_binding, 10)})`));
  }
  if (reflected.material_ubo_glsl_point !== 4) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch("material_ubo_glsl", "binding=4", `binding=${_M0MPC13int3Int18to__string_2einner(reflected.material_ubo_glsl_point, 10)}`));
  }
  if (reflected.uv_entry_bytes !== 48) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch("uv_entry", 48, reflected.uv_entry_bytes));
  }
  if (reflected.uv_entry_stride !== 48) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedStrideMismatch("uv_entry", 48, reflected.uv_entry_stride));
  }
  if (reflected.uv_table_max_entries !== 14) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError15UvTableOverflow(reflected.uv_table_max_entries, 14));
  }
  const _bind = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, reflected.uv_table_max_entries - 1 | 0, reflected.uv_entry_stride, reflected.uv_entry_bytes, 672);
  const _uv_last_ok = _bind._0;
  if (!_uv_last_ok) {
    return _M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abiN6constrS5073;
  }
  if (reflected.uv_table_wgsl_group !== 1 || reflected.uv_table_wgsl_binding !== 1) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch("uv_table_wgsl", "group(1) binding(1)", `group(${_M0MPC13int3Int18to__string_2einner(reflected.uv_table_wgsl_group, 10)}) binding(${_M0MPC13int3Int18to__string_2einner(reflected.uv_table_wgsl_binding, 10)})`));
  }
  if (reflected.uv_table_glsl_point !== 5) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch("uv_table_glsl", "binding=5", `binding=${_M0MPC13int3Int18to__string_2einner(reflected.uv_table_glsl_point, 10)}`));
  }
  if (reflected.light_record_bytes !== 80) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch("light_record", 80, reflected.light_record_bytes));
  }
  if (reflected.light_record_stride !== 80) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedStrideMismatch("light_record", 80, reflected.light_record_stride));
  }
  if (reflected.absent_slot_sentinel !== -1) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16SentinelMismatch(-1, reflected.absent_slot_sentinel));
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(reflected.dynamic_offset_example, observed_min_ubo_alignment, reflected.dynamic_offset_example);
  const _dyn_ok = _bind$2._0;
  const _dyn_aligned = _bind$2._1;
  if (!_dyn_ok || _dyn_aligned !== reflected.dynamic_offset_example) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError22UnalignedDynamicOffset(reflected.dynamic_offset_example, observed_min_ubo_alignment));
  }
  const expected_fields = _M0FP39hoskinson9jenevelle10v5__shader35canonical__material__field__offsets();
  if (reflected.material_field_offsets.len !== expected_fields.len) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch("material_field_offsets_count", expected_fields.len, reflected.material_field_offsets.len));
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < expected_fields.len) {
      if (i < 0 || i >= expected_fields.len) {
        $panic();
      }
      const exp = expected_fields.buf[i];
      const _bind$3 = reflected.material_field_offsets;
      if (i < 0 || i >= _bind$3.len) {
        $panic();
      }
      const act = _bind$3.buf[i];
      let _tmp$2;
      const _p = act.name;
      const _p$2 = exp.name;
      if (!(_p === _p$2)) {
        _tmp$2 = true;
      } else {
        _tmp$2 = act.byte_offset !== exp.byte_offset;
      }
      if (_tmp$2) {
        return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedOffsetMismatch(exp.name, exp.byte_offset, act.byte_offset));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok(undefined);
}
function _M0IP39hoskinson9jenevelle14v5__webgpu__hw19RequestedRenderModePB2Eq5equal(_x_263, _x_264) {
  switch (_x_263) {
    case 0: {
      if (_x_264 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_264 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_264 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw21HardwareEvidenceClass16to__wire__string(self) {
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
      return "unknown";
    }
    default: {
      return "unsupported";
    }
  }
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw21HardwareEvidenceClass25native__hardware__verdict(self) {
  _L: {
    switch (self) {
      case 0: {
        return 1;
      }
      case 1: {
        break _L;
      }
      case 2: {
        break _L;
      }
      case 3: {
        break _L;
      }
      default: {
        return 7;
      }
    }
  }
  return 6;
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation3new(has_gpu_api, adapter_present, is_fallback_adapter, vendor, architecture, device, description) {
  return new _M0TP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation(has_gpu_api, adapter_present, is_fallback_adapter, vendor, architecture, device, description);
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation19unavailable_2einner(has_gpu_api) {
  return new _M0TP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation(has_gpu_api, false, -1, "", "", "", "");
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw27GraphicsCorroborationSource26is__trusted__corroboration(self) {
  switch (self) {
    case 0: {
      return true;
    }
    case 1: {
      return true;
    }
    case 2: {
      return false;
    }
    default: {
      return false;
    }
  }
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence24shaded__complete_2einner(submissions, readbacks) {
  return new _M0TP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence(true, submissions, readbacks, true, true, true);
}
function _M0MP39hoskinson9jenevelle14v5__webgpu__hw22DeviceGenerationHandle3new(generation, resource_id, kind, canvas_id) {
  return new _M0TP39hoskinson9jenevelle14v5__webgpu__hw22DeviceGenerationHandle(generation, resource_id, kind, canvas_id, false);
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw21is__ascii__whitespace(ch) {
  return ch === 32 || (ch === 9 || (ch === 10 || ch === 13));
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(s) {
  const _bind = s.length;
  let _tmp = 0;
  while (true) {
    const _string_index = _tmp;
    if (_string_index < _bind) {
      let _decoded_next_string_index;
      let _decoded_char;
      _L: {
        const _bind$2 = s.charCodeAt(_string_index);
        if (_bind$2 >= 55296 && _bind$2 <= 56319 && (_string_index + 1 | 0) < _bind) {
          const _bind$3 = s.charCodeAt(_string_index + 1 | 0);
          if (_bind$3 >= 56320 && _bind$3 <= 57343) {
            const _tmp$2 = _string_index + 2 | 0;
            const _p = (((Math.imul(_bind$2 - 55296 | 0, 1024) | 0) + _bind$3 | 0) - 56320 | 0) + 65536 | 0;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          } else {
            const _tmp$2 = _string_index + 1 | 0;
            const _p = _bind$2;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          }
        } else {
          const _tmp$2 = _string_index + 1 | 0;
          const _p = _bind$2;
          _decoded_next_string_index = _tmp$2;
          _decoded_char = _p;
          break _L;
        }
      }
      if (!_M0FP39hoskinson9jenevelle14v5__webgpu__hw21is__ascii__whitespace(_decoded_char)) {
        return false;
      }
      _tmp = _decoded_next_string_index;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw18ascii__lower__char(ch) {
  const code = ch;
  return code >= 65 && code <= 90 ? code + 32 | 0 : ch;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw16is__ascii__alnum(ch) {
  const code = ch;
  return code >= 97 && code <= 122 || (code >= 65 && code <= 90 || code >= 48 && code <= 57);
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw16to__lower__chars(s) {
  const out = new _M0TPB5ArrayGcE([], 0);
  const _bind = s.length;
  let _tmp = 0;
  while (true) {
    const _string_index = _tmp;
    if (_string_index < _bind) {
      let _decoded_next_string_index;
      let _decoded_char;
      _L: {
        const _bind$2 = s.charCodeAt(_string_index);
        if (_bind$2 >= 55296 && _bind$2 <= 56319 && (_string_index + 1 | 0) < _bind) {
          const _bind$3 = s.charCodeAt(_string_index + 1 | 0);
          if (_bind$3 >= 56320 && _bind$3 <= 57343) {
            const _tmp$2 = _string_index + 2 | 0;
            const _p = (((Math.imul(_bind$2 - 55296 | 0, 1024) | 0) + _bind$3 | 0) - 56320 | 0) + 65536 | 0;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          } else {
            const _tmp$2 = _string_index + 1 | 0;
            const _p = _bind$2;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          }
        } else {
          const _tmp$2 = _string_index + 1 | 0;
          const _p = _bind$2;
          _decoded_next_string_index = _tmp$2;
          _decoded_char = _p;
          break _L;
        }
      }
      _M0MPC15array5Array4pushGcE(out, _M0FP39hoskinson9jenevelle14v5__webgpu__hw18ascii__lower__char(_decoded_char));
      _tmp = _decoded_next_string_index;
      continue;
    } else {
      break;
    }
  }
  return out;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw26contains__substring__chars(haystack, needle) {
  const hlen = haystack.len;
  const nlen = needle.len;
  if (nlen === 0) {
    return true;
  }
  if (nlen > hlen) {
    return false;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i <= (hlen - nlen | 0)) {
      let matched = true;
      let _tmp$2 = 0;
      while (true) {
        const j = _tmp$2;
        if (j < nlen) {
          const _bind = i + j | 0;
          if (_bind < 0 || _bind >= haystack.len) {
            $panic();
          }
          const _tmp$3 = haystack.buf[_bind];
          if (j < 0 || j >= needle.len) {
            $panic();
          }
          if (_tmp$3 !== needle.buf[j]) {
            matched = false;
            break;
          }
          _tmp$2 = j + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (matched) {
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
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw21contains__word__chars(haystack, needle) {
  const hlen = haystack.len;
  const nlen = needle.len;
  if (nlen === 0 || nlen > hlen) {
    return false;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i <= (hlen - nlen | 0)) {
      let matched = true;
      let _tmp$2 = 0;
      while (true) {
        const j = _tmp$2;
        if (j < nlen) {
          const _bind = i + j | 0;
          if (_bind < 0 || _bind >= haystack.len) {
            $panic();
          }
          const _tmp$3 = haystack.buf[_bind];
          if (j < 0 || j >= needle.len) {
            $panic();
          }
          if (_tmp$3 !== needle.buf[j]) {
            matched = false;
            break;
          }
          _tmp$2 = j + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (matched) {
        let left_ok;
        if (i === 0) {
          left_ok = true;
        } else {
          const _bind = i - 1 | 0;
          if (_bind < 0 || _bind >= haystack.len) {
            $panic();
          }
          left_ok = !_M0FP39hoskinson9jenevelle14v5__webgpu__hw16is__ascii__alnum(haystack.buf[_bind]);
        }
        let right_ok;
        if ((i + nlen | 0) === hlen) {
          right_ok = true;
        } else {
          const _bind = i + nlen | 0;
          if (_bind < 0 || _bind >= haystack.len) {
            $panic();
          }
          right_ok = !_M0FP39hoskinson9jenevelle14v5__webgpu__hw16is__ascii__alnum(haystack.buf[_bind]);
        }
        if (left_ok && right_ok) {
          return true;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw33detect__software__renderer__token(text) {
  if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(text)) {
    return undefined;
  }
  const hay = _M0FP39hoskinson9jenevelle14v5__webgpu__hw16to__lower__chars(text);
  let substring_tokens_buf = ["swiftshader", "llvmpipe", "lavapipe", "softpipe", "microsoft basic render", "basic render driver", "swrast", "software rasterizer", "software renderer"];
  let substring_tokens_len = 9;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < substring_tokens_len) {
      if (i < 0 || i >= substring_tokens_len) {
        $panic();
      }
      const tok = substring_tokens_buf[i];
      if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw26contains__substring__chars(hay, _M0FP39hoskinson9jenevelle14v5__webgpu__hw16to__lower__chars(tok))) {
        return tok;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw21contains__word__chars(hay, _M0FP39hoskinson9jenevelle14v5__webgpu__hw16to__lower__chars("warp"))) {
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw33detect__software__renderer__tokenN6constrS5156;
  }
  return undefined;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw39detect__software__renderer__in__adapter(adapter) {
  let fields_buf = [adapter.vendor, adapter.architecture, adapter.device, adapter.description];
  let fields_len = 4;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < fields_len) {
      if (i < 0 || i >= fields_len) {
        $panic();
      }
      const _bind = _M0FP39hoskinson9jenevelle14v5__webgpu__hw33detect__software__renderer__token(fields_buf[i]);
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _tok = _Some;
        return _tok;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw40detect__software__renderer__in__graphics(graphics) {
  let fields_buf = [graphics.gpu_model, graphics.driver, graphics.graphics_backend];
  let fields_len = 3;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < fields_len) {
      if (i < 0 || i >= fields_len) {
        $panic();
      }
      const _bind = _M0FP39hoskinson9jenevelle14v5__webgpu__hw33detect__software__renderer__token(fields_buf[i]);
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _tok = _Some;
        return _tok;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(evidence_class, primary_reason, failed_conditions, input, corroborated_graphics) {
  return new _M0TP39hoskinson9jenevelle14v5__webgpu__hw19QualificationResult(evidence_class, _M0MP39hoskinson9jenevelle14v5__webgpu__hw21HardwareEvidenceClass25native__hardware__verdict(evidence_class), primary_reason, failed_conditions, input.adapter, corroborated_graphics);
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidence(input) {
  if (_M0IP39hoskinson9jenevelle14v5__webgpu__hw19RequestedRenderModePB2Eq5equal(input.requested_mode, 2)) {
    if (input.webgl2.context_acquired && input.webgl2.live_pixels_verified) {
      return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(2, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([], 0), input, input.host_graphics);
    }
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(3, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29ForcedWebGl2MissingLivePixels__], 1), input, input.host_graphics);
  }
  if (input.adapter.adapter_present) {
    const _bind = _M0FP39hoskinson9jenevelle14v5__webgpu__hw39detect__software__renderer__in__adapter(input.adapter);
    if (_bind === undefined) {
    } else {
      const _Some = _bind;
      const _tok = _Some;
      const reason = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24SoftwareRendererObserved(_tok);
      return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(1, reason, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([reason], 1), input, input.host_graphics);
    }
    const _bind$2 = input.host_graphics;
    if (_bind$2 === undefined) {
    } else {
      const _Some = _bind$2;
      const _rec = _Some;
      const _bind$3 = _M0FP39hoskinson9jenevelle14v5__webgpu__hw40detect__software__renderer__in__graphics(_rec);
      if (_bind$3 === undefined) {
      } else {
        const _Some$2 = _bind$3;
        const _tok = _Some$2;
        const reason = new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24SoftwareRendererObserved(_tok);
        return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(1, reason, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([reason], 1), input, input.host_graphics);
      }
    }
    const _bind$3 = input.adapter.is_fallback_adapter;
    if (_bind$3 === -1) {
    } else {
      const _Some = _bind$3;
      const _x = _Some;
      if (_x === true) {
        return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(1, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet__], 1), input, input.host_graphics);
      }
    }
  }
  const webgpu_not_executed = !input.adapter.has_gpu_api || (!input.adapter.adapter_present || !input.wgsl_execution.real_gpu_device && input.wgsl_execution.wgsl_submissions_succeeded === 0);
  if (webgpu_not_executed && (input.webgl2.context_acquired && input.webgl2.live_pixels_verified)) {
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(2, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26LiveWebGl2FallbackObserved__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([], 0), input, input.host_graphics);
  }
  if (!input.adapter.has_gpu_api || (!input.adapter.adapter_present || input.webgpu_explicitly_unsupported)) {
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(4, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([_M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason29WebGpuApiOrAdapterUnavailable__], 1), input, input.host_graphics);
  }
  const failures = new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([], 0);
  const _bind = input.adapter.is_fallback_adapter;
  if (_bind === -1) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason26MissingFallbackObservation__);
  } else {
    const _Some = _bind;
    const _x = _Some;
    if (_x === false) {
    } else {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason22FallbackAdapterFlagSet__);
    }
  }
  if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(input.adapter.vendor)) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason18EmptyAdapterVendor__);
  }
  if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(input.adapter.architecture)) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason24EmptyAdapterArchitecture__);
  }
  if (!input.wgsl_execution.real_gpu_device) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason20MissingRealGpuDevice__);
  }
  if (input.wgsl_execution.wgsl_submissions_succeeded <= 0) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23NoNativeWgslSubmissions__);
  }
  if (input.wgsl_execution.readbacks_succeeded <= 0) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason17NoNativeReadbacks__);
  }
  let trusted_record = undefined;
  const _bind$2 = input.host_graphics;
  if (_bind$2 === undefined) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25MissingHostGraphicsRecord__);
  } else {
    const _Some = _bind$2;
    const _rec = _Some;
    let rec_ok = true;
    if (!_M0MP39hoskinson9jenevelle14v5__webgpu__hw27GraphicsCorroborationSource26is__trusted__corroboration(_rec.source)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason28UncorroboratedGraphicsSource__);
      rec_ok = false;
    }
    let _tmp;
    if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(input.execution_id)) {
      _tmp = true;
    } else {
      let _tmp$2;
      if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(_rec.execution_id)) {
        _tmp$2 = true;
      } else {
        const _p = _rec.execution_id;
        const _p$2 = input.execution_id;
        _tmp$2 = !(_p === _p$2);
      }
      _tmp = _tmp$2;
    }
    if (_tmp) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason25ExecutionIdentityMismatch__);
      rec_ok = false;
    }
    if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(_rec.gpu_model)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5185);
      rec_ok = false;
    }
    if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(_rec.driver)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5186);
      rec_ok = false;
    }
    if (_M0FP39hoskinson9jenevelle14v5__webgpu__hw9is__blank(_rec.graphics_backend)) {
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(failures, _M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidenceN6constrS5187);
      rec_ok = false;
    }
    if (rec_ok) {
      trusted_record = _rec;
    }
  }
  if (failures.len === 0) {
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(0, _M0DTP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReason23QualifiedHardwareWebGpu__, new _M0TPB5ArrayGRP39hoskinson9jenevelle14v5__webgpu__hw19QualificationReasonE([], 0), input, trusted_record);
  } else {
    if (0 >= failures.len) {
      $panic();
    }
    return _M0FP39hoskinson9jenevelle14v5__webgpu__hw12make__result(3, failures.buf[0], failures, input, trusted_record);
  }
}
function _M0FP39hoskinson9jenevelle14v5__webgpu__hw25admit__generation__handle(handle, active_generation) {
  if (handle.retired) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE3Err(new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError22RetiredHandleSubmitted(handle.resource_id));
  }
  const _p = handle.generation;
  if (!(active_generation >= 1 && _p === active_generation)) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE3Err(new _M0DTP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractError21StaleDeviceGeneration(handle.generation, active_generation));
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle14v5__webgpu__hw21HardwareContractErrorE2Ok(undefined);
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
function _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5label(self) {
  switch (self) {
    case 0: {
      return "L0";
    }
    case 1: {
      return "L1";
    }
    case 2: {
      return "L2";
    }
    default: {
      return "L3";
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
function _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parse(raw) {
  switch (raw) {
    case "L0": {
      return _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5221;
    }
    case "L1": {
      return _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5222;
    }
    case "L2": {
      return _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5223;
    }
    case "L3": {
      return _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parseN6constrS5224;
    }
    default: {
      return undefined;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5label(self) {
  switch (self) {
    case 0: {
      return "proved";
    }
    case 1: {
      return "passed";
    }
    case 2: {
      return "failed";
    }
    case 3: {
      return "disproved";
    }
    case 4: {
      return "counterexample";
    }
    case 5: {
      return "timeout";
    }
    case 6: {
      return "unknown";
    }
    case 7: {
      return "unsupported";
    }
    case 8: {
      return "cancelled";
    }
    default: {
      return "tool-error";
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(raw) {
  switch (raw) {
    case "proved": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5227;
    }
    case "passed": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5228;
    }
    case "failed": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5229;
    }
    case "disproved": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5230;
    }
    case "counterexample": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5231;
    }
    case "timeout": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5232;
    }
    case "unknown": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5233;
    }
    case "unsupported": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5234;
    }
    case "cancelled": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5235;
    }
    case "tool-error": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS5236;
    }
    default: {
      return undefined;
    }
  }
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
function _M0FP39hoskinson9jenevelle10v5__render32orchestrate__frame__upload__plan(frame, material_count, uv_entries_per_material, light_count, observed_min_ubo_alignment, arena_capacity_bytes) {
  const _bind = _M0FP39hoskinson9jenevelle10v5__render22validate__frame__input(frame);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidFrame(_e));
  }
  if (material_count < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidCount("material", material_count));
  }
  if (light_count < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError12InvalidCount("light", light_count));
  }
  if (uv_entries_per_material < 0 || uv_entries_per_material > 14) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError22UvEntryCountOutOfRange(uv_entries_per_material));
  }
  const material_slots = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render15ArenaUploadSlotE([], 0);
  const uv_table_slots = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render15ArenaUploadSlotE([], 0);
  const light_slots = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render15ArenaUploadSlotE([], 0);
  let cursor = 0;
  if (material_count > 0) {
    const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(256, observed_min_ubo_alignment, arena_capacity_bytes);
    const _stride_ok = _bind$2._0;
    const _mat_stride = _bind$2._1;
    if (!_stride_ok) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected("material_ubo", 256, observed_min_ubo_alignment, arena_capacity_bytes));
    }
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < material_count) {
        const _bind$3 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(cursor, i, _mat_stride, 256, arena_capacity_bytes);
        const _off_ok = _bind$3._0;
        const _off = _bind$3._1;
        if (!_off_ok) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError14OffsetRejected("material_ubo", i, cursor, _mat_stride, 256, arena_capacity_bytes));
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(material_slots, new _M0TP39hoskinson9jenevelle10v5__render15ArenaUploadSlot("material_ubo", i, _off, 256, _mat_stride, frame.renderer_generation));
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _bind$3 = material_slots.len - 1 | 0;
    if (_bind$3 < 0 || _bind$3 >= material_slots.len) {
      $panic();
    }
    const last_mat = material_slots.buf[_bind$3];
    cursor = last_mat.byte_offset + last_mat.record_bytes | 0;
  }
  if (material_count > 0 && uv_entries_per_material > 0) {
    const uv_table_bytes = Math.imul(uv_entries_per_material, 48) | 0;
    const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(cursor, observed_min_ubo_alignment, arena_capacity_bytes);
    const _base_ok = _bind$2._0;
    const _uv_base = _bind$2._1;
    if (!_base_ok) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected("uv_table_base", cursor, observed_min_ubo_alignment, arena_capacity_bytes));
    }
    const _bind$3 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(uv_table_bytes, observed_min_ubo_alignment, arena_capacity_bytes);
    const _stride_ok = _bind$3._0;
    const _uv_stride = _bind$3._1;
    if (!_stride_ok) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected("uv_table_stride", uv_table_bytes, observed_min_ubo_alignment, arena_capacity_bytes));
    }
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < material_count) {
        const _bind$4 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(_uv_base, i, _uv_stride, uv_table_bytes, arena_capacity_bytes);
        const _off_ok = _bind$4._0;
        const _off = _bind$4._1;
        if (!_off_ok) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError14OffsetRejected("uv_table", i, _uv_base, _uv_stride, uv_table_bytes, arena_capacity_bytes));
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(uv_table_slots, new _M0TP39hoskinson9jenevelle10v5__render15ArenaUploadSlot("uv_table", i, _off, uv_table_bytes, _uv_stride, frame.renderer_generation));
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _bind$4 = uv_table_slots.len - 1 | 0;
    if (_bind$4 < 0 || _bind$4 >= uv_table_slots.len) {
      $panic();
    }
    const last_uv = uv_table_slots.buf[_bind$4];
    cursor = last_uv.byte_offset + last_uv.record_bytes | 0;
  }
  if (light_count > 0) {
    const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(cursor, observed_min_ubo_alignment, arena_capacity_bytes);
    const _base_ok = _bind$2._0;
    const _light_base = _bind$2._1;
    if (!_base_ok) {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError17AlignmentRejected("light_ubo_base", cursor, observed_min_ubo_alignment, arena_capacity_bytes));
    }
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < light_count) {
        const _bind$3 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(_light_base, i, 80, 80, arena_capacity_bytes);
        const _off_ok = _bind$3._0;
        const _off = _bind$3._1;
        if (!_off_ok) {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render24UploadOrchestrationError14OffsetRejected("light_record", i, _light_base, 80, 80, arena_capacity_bytes));
        }
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(light_slots, new _M0TP39hoskinson9jenevelle10v5__render15ArenaUploadSlot("light_record", i, _off, 80, 80, frame.renderer_generation));
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _bind$3 = light_slots.len - 1 | 0;
    if (_bind$3 < 0 || _bind$3 >= light_slots.len) {
      $panic();
    }
    const last_light = light_slots.buf[_bind$3];
    cursor = last_light.byte_offset + last_light.record_bytes | 0;
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlanRP39hoskinson9jenevelle10v5__render24UploadOrchestrationErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render28FrameUploadOrchestrationPlan(frame, "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146", observed_min_ubo_alignment, arena_capacity_bytes, material_slots, uv_table_slots, light_slots, cursor));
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
function _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5label(self) {
  switch (self) {
    case 0: {
      return "model";
    }
    case 1: {
      return "implementation";
    }
    default: {
      return "empirical";
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parse(raw) {
  switch (raw) {
    case "model": {
      return _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5298;
    }
    case "implementation": {
      return _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5299;
    }
    case "empirical": {
      return _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parseN6constrS5300;
    }
    default: {
      return undefined;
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
function _M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidence(candidate_tree, required_requirement_ids, items) {
  if (required_requirement_ids.len === 0 || items.len === 0) {
    return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__);
  }
  const _bind = [];
  const required_set = _M0MPB3Map3MapGsbE(new _M0TPB9ArrayViewGUsbEE(_bind, 0, 0), undefined);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < required_requirement_ids.len) {
      if (i < 0 || i >= required_requirement_ids.len) {
        $panic();
      }
      const rid = required_requirement_ids.buf[i];
      if (rid.length === 0) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__);
      }
      if (_M0MPB3Map8containsGsbE(required_set, rid)) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError22DuplicateRequirementId(rid));
      }
      _M0MPB3Map3setGsbE(required_set, rid, true);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$2 = [];
  const seen = _M0MPB3Map3MapGsbE(new _M0TPB9ArrayViewGUsbEE(_bind$2, 0, 0), undefined);
  const out = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordE([], 0);
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < items.len) {
      if (i < 0 || i >= items.len) {
        $panic();
      }
      const item = items.buf[i];
      const rid = item.request.requirement_id;
      if (rid.length === 0) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__);
      }
      if (!_M0MPB3Map8containsGsbE(required_set, rid)) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23UnexpectedRequirementId(rid));
      }
      if (_M0MPB3Map8containsGsbE(seen, rid)) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError22DuplicateRequirementId(rid));
      }
      _M0MPB3Map3setGsbE(seen, rid, true);
      const _tmp$3 = item.request;
      const bound = new _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(new _M0TP39hoskinson9jenevelle10v5__render24ReceiptAttachmentRequest(_tmp$3.requirement_id, candidate_tree, _tmp$3.receipt_tree, _tmp$3.expected_scope, _tmp$3.receipt_scope, _tmp$3.observed_verdict, _tmp$3.claimed_verdict, _tmp$3.observed_tier, _tmp$3.claimed_tier, _tmp$3.receipt_path, _tmp$3.receipt_sha256), item.observed_requirement_id, item.expected_receipt_path, item.rehashed_receipt_sha256);
      const _bind$3 = _M0FP39hoskinson9jenevelle10v5__render34admit__verified__evidence__receipt(bound);
      if (_bind$3.$tag === 0) {
        const _Err = _bind$3;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_e);
      } else {
        const _Ok = _bind$3;
        const _rec = _Ok._0;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(out, _rec);
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp$3;
    if (i < required_requirement_ids.len) {
      if (i < 0 || i >= required_requirement_ids.len) {
        $panic();
      }
      const rid = required_requirement_ids.buf[i];
      if (!_M0MPB3Map8containsGsbE(seen, rid)) {
        return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError24MissingLedgerRequirement(rid));
      }
      _tmp$3 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (out.len !== required_requirement_ids.len) {
    return _M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidenceN6constrS5313;
  }
  return new _M0DTPB6ResultGRPB5ArrayGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok(out);
}
function _M0FP39hoskinson9jenevelle10v5__render18is__finite__double(x) {
  return x === x && (x !== 1 / 0 && x !== -1 / 0);
}
function _M0FP39hoskinson9jenevelle10v5__render26admit__primitive__coverage(req) {
  if (req.primitive_id < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render13CoverageError19NegativePrimitiveId(req.primitive_id));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render18is__finite__double(req.alpha_cutoff)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render13CoverageError20NonFiniteAlphaCutoff(req.alpha_cutoff));
  }
  if (req.alpha_cutoff < 0 || req.alpha_cutoff > 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render13CoverageError21AlphaCutoffOutOfRange(req.alpha_cutoff));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render18is__finite__double(req.view_depth)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render13CoverageError18NonFiniteViewDepth(req.view_depth));
  }
  const cull_mode = req.double_sided ? 1 : 0;
  const flip_backface = req.double_sided;
  const _bind = req.alpha_mode;
  switch (_bind) {
    case 0: {
      return req.has_transmission ? new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicy(req.primitive_id, 0, 1, true, false, cull_mode, flip_backface, false, req.alpha_cutoff, 1, req.view_depth)) : new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicy(req.primitive_id, 0, 0, true, true, cull_mode, flip_backface, false, req.alpha_cutoff, 0, req.view_depth));
    }
    case 1: {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicy(req.primitive_id, 1, 0, true, true, cull_mode, flip_backface, true, req.alpha_cutoff, 0, req.view_depth));
    }
    default: {
      return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyRP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicy(req.primitive_id, 2, 1, true, false, cull_mode, flip_backface, false, req.alpha_cutoff, 1, req.view_depth));
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__render27plan__coverage__draw__order(requests) {
  const opaque_masked = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyE([], 0);
  const blend = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < requests.len) {
      if (i < 0 || i >= requests.len) {
        $panic();
      }
      const _bind = _M0FP39hoskinson9jenevelle10v5__render26admit__primitive__coverage(requests.buf[i]);
      if (_bind.$tag === 0) {
        const _Err = _bind;
        const _e = _Err._0;
        return new _M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE3Err(_e);
      } else {
        const _Ok = _bind;
        const _policy = _Ok._0;
        const _bind$2 = _policy.pass_bucket;
        if (_bind$2 === 0) {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(opaque_masked, _policy);
        } else {
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(blend, _policy);
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$2 = 1;
  while (true) {
    const i = _tmp$2;
    if (i < opaque_masked.len) {
      if (i < 0 || i >= opaque_masked.len) {
        $panic();
      }
      const key = opaque_masked.buf[i];
      let j = i - 1 | 0;
      while (true) {
        let _tmp$3;
        if (j >= 0) {
          const _bind = j;
          if (_bind < 0 || _bind >= opaque_masked.len) {
            $panic();
          }
          _tmp$3 = opaque_masked.buf[_bind].primitive_id > key.primitive_id;
        } else {
          _tmp$3 = false;
        }
        if (_tmp$3) {
          const _bind = j + 1 | 0;
          const _bind$2 = j;
          if (_bind$2 < 0 || _bind$2 >= opaque_masked.len) {
            $panic();
          }
          const _bind$3 = opaque_masked.buf[_bind$2];
          if (_bind < 0 || _bind >= opaque_masked.len) {
            $panic();
          }
          opaque_masked.buf[_bind] = _bind$3;
          j = j - 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind = j + 1 | 0;
      if (_bind < 0 || _bind >= opaque_masked.len) {
        $panic();
      }
      opaque_masked.buf[_bind] = key;
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = 1;
  while (true) {
    const i = _tmp$3;
    if (i < blend.len) {
      if (i < 0 || i >= blend.len) {
        $panic();
      }
      const key = blend.buf[i];
      let j = i - 1 | 0;
      while (true) {
        let _tmp$4;
        if (j >= 0) {
          let _tmp$5;
          const _bind = j;
          if (_bind < 0 || _bind >= blend.len) {
            $panic();
          }
          if (blend.buf[_bind].view_depth < key.view_depth) {
            _tmp$5 = true;
          } else {
            let _tmp$6;
            const _bind$2 = j;
            if (_bind$2 < 0 || _bind$2 >= blend.len) {
              $panic();
            }
            if (blend.buf[_bind$2].view_depth === key.view_depth) {
              const _bind$3 = j;
              if (_bind$3 < 0 || _bind$3 >= blend.len) {
                $panic();
              }
              _tmp$6 = blend.buf[_bind$3].primitive_id > key.primitive_id;
            } else {
              _tmp$6 = false;
            }
            _tmp$5 = _tmp$6;
          }
          _tmp$4 = _tmp$5;
        } else {
          _tmp$4 = false;
        }
        if (_tmp$4) {
          const _bind = j + 1 | 0;
          const _bind$2 = j;
          if (_bind$2 < 0 || _bind$2 >= blend.len) {
            $panic();
          }
          const _bind$3 = blend.buf[_bind$2];
          if (_bind < 0 || _bind >= blend.len) {
            $panic();
          }
          blend.buf[_bind] = _bind$3;
          j = j - 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind = j + 1 | 0;
      if (_bind < 0 || _bind >= blend.len) {
        $panic();
      }
      blend.buf[_bind] = key;
      _tmp$3 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGURPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyERPB5ArrayGRP39hoskinson9jenevelle10v5__render22AssignedCoveragePolicyEERP39hoskinson9jenevelle10v5__render13CoverageErrorE2Ok({ _0: opaque_masked, _1: blend });
}
function _M0MP39hoskinson9jenevelle10v5__render22CandidateBackendTarget5label(self) {
  if (self === 0) {
    return "webgpu";
  } else {
    return "webgl2";
  }
}
function _M0MP39hoskinson9jenevelle10v5__render27RuntimeExecutionObservation10unobserved() {
  return new _M0TP39hoskinson9jenevelle10v5__render27RuntimeExecutionObservation("", false, -1, "", "", "", "", false, false, false, "", false, false);
}
function _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lights() {
  return new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__lighting10LightEntryE([_M0FP39hoskinson9jenevelle10v5__render26default__candidate__lightsN6recordS5381], 1);
}
function _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requests() {
  return new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render24PrimitiveCoverageRequestE([_M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5382, _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5383, _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requestsN6recordS5384], 3);
}
function _M0FP39hoskinson9jenevelle10v5__render38classify__observed__runtime__execution(backend_target, obs) {
  if (obs.execution_id.length === 0) {
    return _M0MP39hoskinson9jenevelle14v5__webgpu__hw21HardwareEvidenceClass16to__wire__string(3);
  }
  const adapter = obs.webgpu_adapter_present ? _M0MP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation3new(true, true, obs.webgpu_is_fallback_adapter, obs.webgpu_vendor, obs.webgpu_architecture, obs.webgpu_device, obs.webgpu_description) : _M0MP39hoskinson9jenevelle14v5__webgpu__hw18AdapterObservation19unavailable_2einner(false);
  const wgsl_exec = obs.webgpu_native_submit_verified ? _M0MP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence24shaded__complete_2einner(3, 3) : _M0MP39hoskinson9jenevelle14v5__webgpu__hw27NativeWgslExecutionEvidence4noneN6recordS5101;
  const webgl2_obs = new _M0TP39hoskinson9jenevelle14v5__webgpu__hw17WebGl2Observation(obs.webgl2_context_acquired, obs.webgl2_live_pixels_verified, obs.webgl2_renderer_string);
  const host_graphics = obs.host_graphics_corroborated && (obs.execution_id.length > 0 && obs.webgpu_vendor.length > 0) ? new _M0TP39hoskinson9jenevelle14v5__webgpu__hw18HostGraphicsRecord(0, obs.execution_id, `${obs.webgpu_vendor} ${obs.webgpu_architecture}`, "corroborated", "d3d12_or_metal_or_vulkan") : undefined;
  let requested_mode;
  if (backend_target === 0) {
    requested_mode = 1;
  } else {
    requested_mode = 2;
  }
  const qual_input = new _M0TP39hoskinson9jenevelle14v5__webgpu__hw18QualificationInput(obs.execution_id, requested_mode, adapter, wgsl_exec, webgl2_obs, host_graphics, obs.webgpu_explicitly_unsupported);
  return _M0MP39hoskinson9jenevelle14v5__webgpu__hw21HardwareEvidenceClass16to__wire__string(_M0FP39hoskinson9jenevelle14v5__webgpu__hw28classify__hardware__evidence(qual_input).evidence_class);
}
function _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einner(frame, backend_target, gltf_material_json, light_entries, coverage_requests, arena_capacity_bytes, runtime_obs) {
  const _bind = _M0FP39hoskinson9jenevelle10v5__render22validate__frame__input(frame);
  if (_bind.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5393;
  }
  if (frame.renderer_generation < 1) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5394;
  }
  let material_ir;
  if (gltf_material_json === undefined) {
    material_ir = _M0MP39hoskinson9jenevelle12v5__material10MaterialIR13default__core();
  } else {
    const _Some = gltf_material_json;
    const _raw_json = _Some;
    const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material28decode__gltf__material__json(_raw_json, 0, undefined, -1, -1, undefined, undefined);
    if (_bind$2.$tag === 0) {
      return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5395;
    } else {
      const _Ok = _bind$2;
      material_ir = _Ok._0;
    }
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__material33compile__material__record_2einner(material_ir, _M0MP39hoskinson9jenevelle12v5__material19MaterialPackOptions17default__unpackedN6recordS4030);
  let compiled_material;
  if (_bind$2.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5396;
  } else {
    const _Ok = _bind$2;
    compiled_material = _Ok._0;
  }
  const reflected_abi = _M0FP39hoskinson9jenevelle10v5__shader41canonical__reflected__abi__layout_2einner(256);
  const _bind$3 = _M0FP39hoskinson9jenevelle10v5__shader24validate__reflected__abi(reflected_abi, 256);
  if (_bind$3.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5397;
  }
  const variant_plan = _M0FP39hoskinson9jenevelle10v5__shader34canonical__fragment__variant__plan(1);
  let stage_limits;
  if (backend_target === 0) {
    stage_limits = _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits();
  } else {
    stage_limits = _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits();
  }
  const _bind$4 = _M0FP39hoskinson9jenevelle10v5__shader30validate__fragment__unit__plan(variant_plan, stage_limits);
  let unit_summary;
  if (_bind$4.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5398;
  } else {
    const _Ok = _bind$4;
    unit_summary = _Ok._0;
  }
  let light_budget;
  if (backend_target === 0) {
    light_budget = _M0MP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile16webgpu__portableN6recordS2592;
  } else {
    light_budget = _M0MP39hoskinson9jenevelle12v5__lighting18LightBudgetProfile16webgl2__portableN6recordS2593;
  }
  const _bind$5 = _M0FP39hoskinson9jenevelle12v5__lighting45select__bounded__light__list__for__generation(light_entries, undefined, light_budget, frame.renderer_generation, frame.renderer_generation);
  let light_list;
  if (_bind$5.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5399;
  } else {
    const _Ok = _bind$5;
    light_list = _Ok._0;
  }
  const _bind$6 = _M0FP39hoskinson9jenevelle10v5__render32orchestrate__frame__upload__plan(frame, 1, 1, light_list.selected.len, 256, arena_capacity_bytes);
  let upload_plan;
  if (_bind$6.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5400;
  } else {
    const _Ok = _bind$6;
    upload_plan = _Ok._0;
  }
  const fallback_hemi = _M0MP39hoskinson9jenevelle7v5__ibl25AnalyticHemisphereProfile16default__profile();
  const env_binding = _M0MP39hoskinson9jenevelle7v5__ibl24ActiveEnvironmentBinding15initial_2einner(fallback_hemi);
  const _bind$7 = _M0FP39hoskinson9jenevelle7v5__ibl38audit__active__environment__not__blank(env_binding.mode, env_binding.fallback.sky_color_linear);
  if (_bind$7.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5401;
  }
  let hdr_probe;
  if (backend_target === 0) {
    hdr_probe = _M0FP39hoskinson9jenevelle10v5__postfx27default__webgpu__hdr__probe(undefined, -1, -1, undefined);
  } else {
    hdr_probe = _M0FP39hoskinson9jenevelle10v5__postfx27default__webgl2__hdr__probe(undefined, -1, -1, undefined);
  }
  const post_req = _M0MP39hoskinson9jenevelle10v5__postfx15PostPlanRequest24default__hdr__silhouette(undefined, undefined, frame.renderer_generation, frame.renderer_generation, undefined, undefined);
  const _bind$8 = _M0FP39hoskinson9jenevelle10v5__postfx19compile__post__plan(hdr_probe, post_req);
  let post_plan;
  if (_bind$8.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5402;
  } else {
    const _Ok = _bind$8;
    post_plan = _Ok._0;
  }
  const lookdev_fixtures = _M0FP39hoskinson9jenevelle11v5__lookdev23all__required__fixtures();
  const rc4_carry = _M0FP39hoskinson9jenevelle11v5__lookdev43canonical__rc4__round__trip__carry__forward();
  const gen_handle = _M0MP39hoskinson9jenevelle14v5__webgpu__hw22DeviceGenerationHandle3new(frame.renderer_generation, 1, 3, 1);
  const _bind$9 = _M0FP39hoskinson9jenevelle14v5__webgpu__hw25admit__generation__handle(gen_handle, frame.renderer_generation);
  if (_bind$9.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5403;
  }
  const hw_class_str = _M0FP39hoskinson9jenevelle10v5__render38classify__observed__runtime__execution(backend_target, runtime_obs);
  const _bind$10 = _M0FP39hoskinson9jenevelle10v5__render27plan__coverage__draw__order(coverage_requests);
  let _bind$11;
  if (_bind$10.$tag === 0) {
    return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einnerN6constrS5404;
  } else {
    const _Ok = _bind$10;
    _bind$11 = _Ok._0;
  }
  const _opaque_draws = _bind$11._0;
  const _blend_draws = _bind$11._1;
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render20AssembledV5CandidatesE2Ok(new _M0TP39hoskinson9jenevelle10v5__render20AssembledV5Candidate(frame, backend_target, compiled_material.material_digest_sha256, compiled_material.ubo_bytes.length, true, unit_summary.texture_count, upload_plan.total_arena_bytes_used, light_list.selected.len, _M0MP39hoskinson9jenevelle7v5__ibl15EnvironmentMode7as__str(env_binding.mode), post_plan.passes.len, lookdev_fixtures.len, rc4_carry.criteria_version, hw_class_str, _opaque_draws.len, _blend_draws.len));
}
function _M0FP39hoskinson9jenevelle10v5__render30assemble__v5__candidate__frame(frame, backend_target, gltf_material_json, light_entries, coverage_requests, arena_capacity_bytes, runtime_obs$46$opt) {
  let runtime_obs;
  if (runtime_obs$46$opt === undefined) {
    runtime_obs = _M0MP39hoskinson9jenevelle10v5__render27RuntimeExecutionObservation10unobserved();
  } else {
    const _Some = runtime_obs$46$opt;
    runtime_obs = _Some;
  }
  return _M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einner(frame, backend_target, gltf_material_json, light_entries, coverage_requests, arena_capacity_bytes, runtime_obs);
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge23v5__strict__csp__policy() {
  return "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'";
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge34format__assembled__candidate__json(res) {
  if (res.$tag === 0) {
    const _Err = res;
    const _reason = _Err._0;
    return `{\"ok\":false,\"error\":\"${_reason}\"}`;
  } else {
    const _Ok = res;
    const _c = _Ok._0;
    return `{\"ok\":true,\"backend\":\"${_M0MP39hoskinson9jenevelle10v5__render22CandidateBackendTarget5label(_c.backend_target)}\",\"material_digest_sha256\":\"${_c.material_digest_sha256}\",\"material_ubo_bytes\":${_M0MPC13int3Int18to__string_2einner(_c.material_ubo_bytes, 10)},\"fragment_unit_count\":${_M0MPC13int3Int18to__string_2einner(_c.fragment_unit_count, 10)},\"upload_arena_bytes_used\":${_M0MPC13int3Int18to__string_2einner(_c.upload_arena_bytes_used, 10)},\"selected_light_count\":${_M0MPC13int3Int18to__string_2einner(_c.selected_light_count, 10)},\"environment_mode\":\"${_c.environment_mode}\",\"post_pass_count\":${_M0MPC13int3Int18to__string_2einner(_c.post_pass_count, 10)},\"lookdev_fixture_count\":${_M0MPC13int3Int18to__string_2einner(_c.lookdev_fixture_count, 10)},\"hardware_evidence_class\":\"${_c.hardware_evidence_class}\",\"opaque_draw_count\":${_M0MPC13int3Int18to__string_2einner(_c.opaque_draw_count, 10)},\"blend_draw_count\":${_M0MPC13int3Int18to__string_2einner(_c.blend_draw_count, 10)}}`;
  }
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge29v5__assemble__candidate__json(backend, tree, scene_revision, artifact_sha256, profile_sha256, generation) {
  const frame = new _M0TP39hoskinson9jenevelle10v5__render10FrameInput(tree, scene_revision, artifact_sha256, "walk_cycle_01", _M0FP49hoskinson9jenevelle11v5__browser6bridge29v5__assemble__candidate__jsonN6recordS5467, 1, generation, profile_sha256);
  let target;
  if (backend === "webgpu") {
    target = 0;
  } else {
    target = 1;
  }
  return _M0FP49hoskinson9jenevelle11v5__browser6bridge34format__assembled__candidate__json(_M0FP39hoskinson9jenevelle10v5__render30assemble__v5__candidate__frame(frame, target, undefined, _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lights(), _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requests(), 4096, undefined));
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__json(backend, tree, scene_revision, artifact_sha256, profile_sha256, generation, execution_id, webgl2_context_acquired, webgl2_live_pixels_verified, webgl2_renderer_string, webgpu_adapter_present, webgpu_is_fallback_code, webgpu_vendor, webgpu_architecture, webgpu_native_submit_verified, host_graphics_corroborated) {
  const frame = new _M0TP39hoskinson9jenevelle10v5__render10FrameInput(tree, scene_revision, artifact_sha256, "walk_cycle_01", _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6recordS5476, 1, generation, profile_sha256);
  let target;
  if (backend === "webgpu") {
    target = 0;
  } else {
    target = 1;
  }
  const fallback_opt = webgpu_is_fallback_code === 0 ? _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6constrS5477 : webgpu_is_fallback_code === 1 ? _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__jsonN6constrS5478 : -1;
  const obs = new _M0TP39hoskinson9jenevelle10v5__render27RuntimeExecutionObservation(execution_id, webgpu_adapter_present, fallback_opt, webgpu_vendor, webgpu_architecture, "", "", webgpu_native_submit_verified, webgl2_context_acquired, webgl2_live_pixels_verified, webgl2_renderer_string, host_graphics_corroborated, false);
  return _M0FP49hoskinson9jenevelle11v5__browser6bridge34format__assembled__candidate__json(_M0FP39hoskinson9jenevelle10v5__render38assemble__v5__candidate__frame_2einner(frame, target, undefined, _M0FP39hoskinson9jenevelle10v5__render26default__candidate__lights(), _M0FP39hoskinson9jenevelle10v5__render38default__candidate__coverage__requests(), 4096, obs));
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge31format__evidence__error__reason(err) {
  switch (err.$tag) {
    case 0: {
      return "empty_requirement_id";
    }
    case 1: {
      return "empty_or_invalid_receipt_path";
    }
    case 2: {
      return "invalid_receipt_sha256";
    }
    case 3: {
      return "requirement_id_mismatch";
    }
    case 4: {
      return "duplicate_requirement_id";
    }
    case 5: {
      return "missing_ledger_requirement";
    }
    case 6: {
      return "unexpected_requirement_id";
    }
    case 7: {
      return "receipt_path_mismatch";
    }
    case 8: {
      return "receipt_digest_mismatch";
    }
    default: {
      const _KernelAttachmentRefused = err;
      return _KernelAttachmentRefused._1;
    }
  }
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge25v5__admit__evidence__json(requirement_id, observed_requirement_id, candidate_tree, receipt_tree, expected_scope_str, observed_scope_str, observed_verdict_str, claimed_verdict_str, observed_tier_str, claimed_tier_str, expected_receipt_path, receipt_path, declared_receipt_sha256, rehashed_receipt_sha256) {
  const _bind = _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parse(expected_scope_str);
  let exp_scope;
  if (_bind === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_expected_scope\"}";
  } else {
    const _Some = _bind;
    exp_scope = _Some;
  }
  const _bind$2 = _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parse(observed_scope_str);
  let obs_scope;
  if (_bind$2 === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_observed_scope\"}";
  } else {
    const _Some = _bind$2;
    obs_scope = _Some;
  }
  const _bind$3 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(observed_verdict_str);
  let obs_v;
  if (_bind$3 === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_observed_verdict\"}";
  } else {
    const _Some = _bind$3;
    obs_v = _Some;
  }
  const _bind$4 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(claimed_verdict_str);
  let clm_v;
  if (_bind$4 === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_claimed_verdict\"}";
  } else {
    const _Some = _bind$4;
    clm_v = _Some;
  }
  const _bind$5 = _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parse(observed_tier_str);
  let obs_t;
  if (_bind$5 === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_observed_tier\"}";
  } else {
    const _Some = _bind$5;
    obs_t = _Some;
  }
  const _bind$6 = _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parse(claimed_tier_str);
  let clm_t;
  if (_bind$6 === undefined) {
    return "{\"ok\":false,\"reason\":\"invalid_claimed_tier\"}";
  } else {
    const _Some = _bind$6;
    clm_t = _Some;
  }
  const item = new _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(new _M0TP39hoskinson9jenevelle10v5__render24ReceiptAttachmentRequest(requirement_id, candidate_tree, receipt_tree, exp_scope, obs_scope, obs_v, clm_v, obs_t, clm_t, receipt_path, declared_receipt_sha256), observed_requirement_id, expected_receipt_path, rehashed_receipt_sha256);
  const _bind$7 = _M0FP39hoskinson9jenevelle10v5__render34admit__verified__evidence__receipt(item);
  if (_bind$7.$tag === 0) {
    const _Err = _bind$7;
    const _e = _Err._0;
    return `{\"ok\":false,\"reason\":\"${_M0FP49hoskinson9jenevelle11v5__browser6bridge31format__evidence__error__reason(_e)}\"}`;
  } else {
    const _Ok = _bind$7;
    const _rec = _Ok._0;
    return `{\"ok\":true,\"requirement_id\":\"${_rec.requirement_id}\",\"scope\":\"${_M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5label(_rec.scope)}\",\"verdict\":\"${_M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5label(_rec.verdict)}\",\"tier\":\"${_M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5label(_rec.tier)}\",\"receipt_path\":\"${_rec.receipt_path}\",\"receipt_sha256\":\"${_rec.receipt_sha256}\"}`;
  }
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, key) {
  _L: {
    const _bind = _M0MPB3Map3getGsRPC14json4JsonE(obj, key);
    if (_bind === undefined) {
      break _L;
    } else {
      const _Some = _bind;
      const _x = _Some;
      if (_x.$tag === 4) {
        const _String = _x;
        const _s = _String._0;
        return new _M0DTPB6ResultGssE2Ok(_s);
      } else {
        break _L;
      }
    }
  }
  return new _M0DTPB6ResultGssE3Err(`missing_or_non_string_field:${key}`);
}
function _M0FP49hoskinson9jenevelle11v5__browser6bridge37v5__assemble__release__evidence__json(candidate_tree, required_ids_json, manifest_json) {
  let parsed_req;
  let _try_err;
  _L: {
    _L$2: {
      const _bind = _M0FPC14json13parse_2einner(new _M0TPC16string10StringView(required_ids_json, 0, required_ids_json.length), 128, false, false);
      if (_bind.$tag === 1) {
        const _ok = _bind;
        parsed_req = _ok._0;
      } else {
        const _err = _bind;
        _try_err = _err._0;
        break _L$2;
      }
      break _L;
    }
    return "{\"ok\":false,\"reason\":\"invalid_required_ids_json\"}";
  }
  let req_arr;
  if (parsed_req.$tag === 5) {
    const _Array = parsed_req;
    req_arr = _Array._0;
  } else {
    return "{\"ok\":false,\"reason\":\"required_ids_not_json_array\"}";
  }
  const required_ids = new _M0TPB5ArrayGsE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < req_arr.len) {
      if (i < 0 || i >= req_arr.len) {
        $panic();
      }
      const _bind = req_arr.buf[i];
      if (_bind.$tag === 4) {
        const _String = _bind;
        const _s = _String._0;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(required_ids, _s);
      } else {
        return "{\"ok\":false,\"reason\":\"required_id_not_string\"}";
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let parsed;
  let _try_err$2;
  _L$2: {
    _L$3: {
      const _bind = _M0FPC14json13parse_2einner(new _M0TPC16string10StringView(manifest_json, 0, manifest_json.length), 128, false, false);
      if (_bind.$tag === 1) {
        const _ok = _bind;
        parsed = _ok._0;
      } else {
        const _err = _bind;
        _try_err$2 = _err._0;
        break _L$3;
      }
      break _L$2;
    }
    return "{\"ok\":false,\"reason\":\"invalid_manifest_json\"}";
  }
  let arr;
  if (parsed.$tag === 5) {
    const _Array = parsed;
    arr = _Array._0;
  } else {
    return "{\"ok\":false,\"reason\":\"manifest_not_json_array\"}";
  }
  const items = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachmentE([], 0);
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < arr.len) {
      if (i < 0 || i >= arr.len) {
        $panic();
      }
      const _bind = arr.buf[i];
      let obj;
      if (_bind.$tag === 6) {
        const _Object = _bind;
        obj = _Object._0;
      } else {
        return "{\"ok\":false,\"reason\":\"manifest_entry_not_object\"}";
      }
      const _bind$2 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "requirement_id");
      let requirement_id;
      if (_bind$2.$tag === 0) {
        const _Err = _bind$2;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$2;
        requirement_id = _Ok._0;
      }
      const _bind$3 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "observed_requirement_id");
      let observed_requirement_id;
      if (_bind$3.$tag === 0) {
        const _Err = _bind$3;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$3;
        observed_requirement_id = _Ok._0;
      }
      const _bind$4 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "receipt_tree");
      let receipt_tree;
      if (_bind$4.$tag === 0) {
        const _Err = _bind$4;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$4;
        receipt_tree = _Ok._0;
      }
      const _bind$5 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "expected_scope");
      let exp_scope_str;
      if (_bind$5.$tag === 0) {
        const _Err = _bind$5;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$5;
        exp_scope_str = _Ok._0;
      }
      const _bind$6 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "observed_scope");
      let obs_scope_str;
      if (_bind$6.$tag === 0) {
        const _Err = _bind$6;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$6;
        obs_scope_str = _Ok._0;
      }
      const _bind$7 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "observed_verdict");
      let obs_verdict_str;
      if (_bind$7.$tag === 0) {
        const _Err = _bind$7;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$7;
        obs_verdict_str = _Ok._0;
      }
      const _bind$8 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "claimed_verdict");
      let clm_verdict_str;
      if (_bind$8.$tag === 0) {
        const _Err = _bind$8;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$8;
        clm_verdict_str = _Ok._0;
      }
      const _bind$9 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "observed_tier");
      let obs_tier_str;
      if (_bind$9.$tag === 0) {
        const _Err = _bind$9;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$9;
        obs_tier_str = _Ok._0;
      }
      const _bind$10 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "claimed_tier");
      let clm_tier_str;
      if (_bind$10.$tag === 0) {
        const _Err = _bind$10;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$10;
        clm_tier_str = _Ok._0;
      }
      const _bind$11 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "expected_receipt_path");
      let expected_receipt_path;
      if (_bind$11.$tag === 0) {
        const _Err = _bind$11;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$11;
        expected_receipt_path = _Ok._0;
      }
      const _bind$12 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "receipt_path");
      let receipt_path;
      if (_bind$12.$tag === 0) {
        const _Err = _bind$12;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$12;
        receipt_path = _Ok._0;
      }
      const _bind$13 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "declared_receipt_sha256");
      let declared_sha;
      if (_bind$13.$tag === 0) {
        const _Err = _bind$13;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$13;
        declared_sha = _Ok._0;
      }
      const _bind$14 = _M0FP49hoskinson9jenevelle11v5__browser6bridge19json__field__string(obj, "rehashed_receipt_sha256");
      let rehashed_sha;
      if (_bind$14.$tag === 0) {
        const _Err = _bind$14;
        const _e = _Err._0;
        return `{\"ok\":false,\"reason\":\"${_e}\"}`;
      } else {
        const _Ok = _bind$14;
        rehashed_sha = _Ok._0;
      }
      const _bind$15 = _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parse(exp_scope_str);
      let exp_scope;
      if (_bind$15 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_expected_scope\"}";
      } else {
        const _Some = _bind$15;
        exp_scope = _Some;
      }
      const _bind$16 = _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope5parse(obs_scope_str);
      let obs_scope;
      if (_bind$16 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_observed_scope\"}";
      } else {
        const _Some = _bind$16;
        obs_scope = _Some;
      }
      const _bind$17 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(obs_verdict_str);
      let obs_v;
      if (_bind$17 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_observed_verdict\"}";
      } else {
        const _Some = _bind$17;
        obs_v = _Some;
      }
      const _bind$18 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(clm_verdict_str);
      let clm_v;
      if (_bind$18 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_claimed_verdict\"}";
      } else {
        const _Some = _bind$18;
        clm_v = _Some;
      }
      const _bind$19 = _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parse(obs_tier_str);
      let obs_t;
      if (_bind$19 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_observed_tier\"}";
      } else {
        const _Some = _bind$19;
        obs_t = _Some;
      }
      const _bind$20 = _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier5parse(clm_tier_str);
      let clm_t;
      if (_bind$20 === undefined) {
        return "{\"ok\":false,\"reason\":\"invalid_claimed_tier\"}";
      } else {
        const _Some = _bind$20;
        clm_t = _Some;
      }
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__material9UvBindingE(items, new _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(new _M0TP39hoskinson9jenevelle10v5__render24ReceiptAttachmentRequest(requirement_id, candidate_tree, receipt_tree, exp_scope, obs_scope, obs_v, clm_v, obs_t, clm_t, receipt_path, declared_sha), observed_requirement_id, expected_receipt_path, rehashed_sha));
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind = _M0FP39hoskinson9jenevelle10v5__render37assemble__verified__release__evidence(candidate_tree, required_ids, items);
  if (_bind.$tag === 0) {
    const _Err = _bind;
    const _e = _Err._0;
    return `{\"ok\":false,\"reason\":\"${_M0FP49hoskinson9jenevelle11v5__browser6bridge31format__evidence__error__reason(_e)}\"}`;
  } else {
    const _Ok = _bind;
    const _admitted = _Ok._0;
    return `{\"ok\":true,\"admitted_count\":${_M0MPC13int3Int18to__string_2einner(_admitted.len, 10)},\"required_count\":${_M0MPC13int3Int18to__string_2einner(required_ids.len, 10)},\"candidate_tree\":\"${candidate_tree}\"}`;
  }
}
export { _M0FP49hoskinson9jenevelle11v5__browser6bridge23v5__strict__csp__policy as v5_strict_csp_policy, _M0FP49hoskinson9jenevelle11v5__browser6bridge29v5__assemble__candidate__json as v5_assemble_candidate_json, _M0FP49hoskinson9jenevelle11v5__browser6bridge40v5__classify__runtime__observation__json as v5_classify_runtime_observation_json, _M0FP49hoskinson9jenevelle11v5__browser6bridge25v5__admit__evidence__json as v5_admit_evidence_json, _M0FP49hoskinson9jenevelle11v5__browser6bridge37v5__assemble__release__evidence__json as v5_assemble_release_evidence_json }
