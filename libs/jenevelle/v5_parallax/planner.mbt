///|
/// Transactional Jenevelle 2D Parallax frame planner, back-to-front depth sorter,
/// fail-closed admission gate, and current-generation browser evidence verifier
/// (`SWBP-001`–`SWBP-026`, `SWBP-032`, `SWBP-045`, `SWBP-046`).

///|
fn is_faster_than_world(layer : ParallaxLayerConfig) -> Bool {
  let one = Rational::one()
  layer.scroll_x.cmp(one) > 0 || layer.scroll_y.cmp(one) > 0
}

///|
fn layer_sort_cmp(a : ParallaxLayerConfig, b : ParallaxLayerConfig) -> Int {
  let pa = a.plane.ordinal()
  let pb = b.plane.ordinal()
  if pa != pb {
    return pa - pb
  }
  if a.z_order != b.z_order {
    return a.z_order - b.z_order
  }
  a.authored_ordinal - b.authored_ordinal
}

///|
fn validate_layer_descriptor(
  layer : ParallaxLayerConfig,
  profile : ParallaxViewportProfile,
) -> Result[Int?, ParallaxError] {
  if layer.art_scale <= 0 {
    return Err(
      InvalidDimension(
        layer_id=layer.layer_id,
        field="art_scale",
        value=layer.art_scale,
      ),
    )
  }
  if layer.art_width <= 0 {
    return Err(
      InvalidDimension(
        layer_id=layer.layer_id,
        field="art_width",
        value=layer.art_width,
      ),
    )
  }
  if layer.art_height <= 0 {
    return Err(
      InvalidDimension(
        layer_id=layer.layer_id,
        field="art_height",
        value=layer.art_height,
      ),
    )
  }
  match validate_layer_haze_config(layer.layer_id, layer.haze) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let fg_scroll = is_faster_than_world(layer)
  if fg_scroll {
    if layer.z_order <= profile.gameplay_z || layer.plane != Foreground {
      return Err(
        ForegroundDepthViolation(
          layer_id=layer.layer_id,
          z_order=layer.z_order,
          gameplay_z=profile.gameplay_z,
        ),
      )
    }
  }

  match layer.mode {
    Anchored => {
      if fg_scroll {
        return Err(
          ForegroundMarginNotElevated(
            layer_id=layer.layer_id,
            layer_margin=0,
            gameplay_margin=profile.gameplay_ahead,
          ),
        )
      }
      Ok(None)
    }
    Repeat(period_x~, period_y~, repeat_x~, repeat_y~, spare_copies~) => {
      if repeat_x && period_x <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="period_x",
            value=period_x,
          ),
        )
      }
      if repeat_y && period_y <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="period_y",
            value=period_y,
          ),
        )
      }
      if spare_copies < PARALLAX_MIN_AHEAD {
        return Err(
          AheadBelowMinimum(layer_id=layer.layer_id, ahead=spare_copies),
        )
      }
      if !check_foreground_policy(
        fg_scroll,
        layer.z_order,
        profile.gameplay_z,
        profile.gameplay_repeat_spares,
        spare_copies,
      ) {
        return Err(
          ForegroundMarginNotElevated(
            layer_id=layer.layer_id,
            layer_margin=spare_copies,
            gameplay_margin=profile.gameplay_repeat_spares,
          ),
        )
      }
      Ok(None)
    }
    StripChunks(strip_w~, chunk_w~, ahead~, repeat_y~, period_y~) => {
      if strip_w <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="strip_w",
            value=strip_w,
          ),
        )
      }
      if chunk_w <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="chunk_w",
            value=chunk_w,
          ),
        )
      }
      if !@v5_parallax_proofs.strip_chunk_divisible(strip_w, chunk_w) {
        return Err(
          NonDividingChunkWidth(layer_id=layer.layer_id, strip_w~, chunk_w~),
        )
      }
      if repeat_y && period_y <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="period_y",
            value=period_y,
          ),
        )
      }
      if ahead < PARALLAX_MIN_AHEAD {
        return Err(AheadBelowMinimum(layer_id=layer.layer_id, ahead~))
      }
      if !check_foreground_policy(
        fg_scroll,
        layer.z_order,
        profile.gameplay_z,
        profile.gameplay_ahead,
        ahead,
      ) {
        return Err(
          ForegroundMarginNotElevated(
            layer_id=layer.layer_id,
            layer_margin=ahead,
            gameplay_margin=profile.gameplay_ahead,
          ),
        )
      }
      let max_ah = if ahead > profile.max_ahead { ahead } else { profile.max_ahead }
      match
        compute_max_window_capacity(
          layer.layer_id,
          profile.max_visible_width,
          chunk_w,
          max_ah,
        ) {
        Err(e) => Err(e)
        Ok(cap) => Ok(Some(cap))
      }
    }
    SparseChunks(chunk_w~, ahead~, density_den~, variant_count~, ..) => {
      if chunk_w <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="chunk_w",
            value=chunk_w,
          ),
        )
      }
      if density_den <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="density_den",
            value=density_den,
          ),
        )
      }
      if variant_count <= 0 {
        return Err(
          InvalidDimension(
            layer_id=layer.layer_id,
            field="variant_count",
            value=variant_count,
          ),
        )
      }
      if ahead < PARALLAX_MIN_AHEAD {
        return Err(AheadBelowMinimum(layer_id=layer.layer_id, ahead~))
      }
      if !check_foreground_policy(
        fg_scroll,
        layer.z_order,
        profile.gameplay_z,
        profile.gameplay_ahead,
        ahead,
      ) {
        return Err(
          ForegroundMarginNotElevated(
            layer_id=layer.layer_id,
            layer_margin=ahead,
            gameplay_margin=profile.gameplay_ahead,
          ),
        )
      }
      let max_ah = if ahead > profile.max_ahead { ahead } else { profile.max_ahead }
      match
        compute_max_window_capacity(
          layer.layer_id,
          profile.max_visible_width,
          chunk_w,
          max_ah,
        ) {
        Err(e) => Err(e)
        Ok(cap) => Ok(Some(cap))
      }
    }
  }
}

///|
/// Stateful transactional Jenevelle 2D parallax planner. Preserves the prior
/// active frame plan whenever any input, validation, capacity, or staging check
/// fails (`SWBP-001`, `SWBP-006`, `SWBP-009`, `SWBP-014`, `SWBP-015`, `SWBP-026`).
#derive(Debug)
pub struct ParallaxPlanner {
  profile : ParallaxViewportProfile
  layers : Array[ParallaxLayerConfig]
  chunk_pools : Map[String, ChunkPoolState]
  mut last_scene_ticket : Int32
  mut last_renderer_generation : Int32
  mut active_plan : ParallaxFramePlan?
}

///|
pub fn ParallaxPlanner::new(
  profile : ParallaxViewportProfile,
  layers : Array[ParallaxLayerConfig],
) -> Result[ParallaxPlanner, ParallaxError] {
  if profile.max_visible_width <= 0 {
    return Err(
      InvalidDimension(
        layer_id="",
        field="max_visible_width",
        value=profile.max_visible_width,
      ),
    )
  }
  if profile.max_ahead < PARALLAX_MIN_AHEAD {
    return Err(AheadBelowMinimum(layer_id="", ahead=profile.max_ahead))
  }
  let seen : Map[String, Bool] = Map([])
  let pools : Map[String, ChunkPoolState] = Map([])
  let sorted_layers : Array[ParallaxLayerConfig] = []
  for layer in layers {
    if seen.contains(layer.layer_id) {
      return Err(DuplicateLayerId(layer.layer_id))
    }
    seen.set(layer.layer_id, true)
    match validate_layer_descriptor(layer, profile) {
      Err(e) => return Err(e)
      Ok(Some(cap)) =>
        match ChunkPoolState::new(layer.layer_id, cap) {
          Err(e) => return Err(e)
          Ok(pool) => pools.set(layer.layer_id, pool)
        }
      Ok(None) => ()
    }
    sorted_layers.push(layer)
  }
  sorted_layers.sort_by(layer_sort_cmp)
  Ok({
    profile,
    layers: sorted_layers,
    chunk_pools: pools,
    last_scene_ticket: -1,
    last_renderer_generation: -1,
    active_plan: None,
  })
}

///|
pub fn ParallaxPlanner::active_plan(self : ParallaxPlanner) -> ParallaxFramePlan? {
  self.active_plan
}

///|
pub fn ParallaxPlanner::pool_for(
  self : ParallaxPlanner,
  layer_id : String,
) -> ChunkPoolState? {
  self.chunk_pools.get(layer_id)
}

///|
fn compute_plan_digest(
  snapshot : ParallaxCameraSnapshot,
  sky_lut_sha256 : String,
  placements : Array[ParallaxLayerPlacement],
  draws : Array[ParallaxDrawRecord],
) -> String {
  let buf = StringBuilder()
  buf.write_string(PARALLAX_SCHEMA_VERSION)
  buf.write_string("|")
  buf.write_string(snapshot.frame.tree)
  buf.write_string("|")
  buf.write_string(snapshot.frame.scene_ticket.to_string())
  buf.write_string("|")
  buf.write_string(snapshot.frame.renderer_generation.to_string())
  buf.write_string("|")
  buf.write_string(snapshot.viewport.snapshot_id.to_string())
  buf.write_string("|")
  buf.write_string(sky_lut_sha256)
  buf.write_string("|")
  buf.write_string(placements.length().to_string())
  buf.write_string("|")
  buf.write_string(draws.length().to_string())
  for d in draws {
    buf.write_string("|")
    buf.write_string(d.layer_id)
    buf.write_string(":")
    buf.write_string(d.plane.ordinal().to_string())
    buf.write_string(":")
    buf.write_string(d.z_order.to_string())
    buf.write_string(":")
    match d.chunk_idx {
      Some(ci) => buf.write_string(ci.to_string())
      None => buf.write_string("_")
    }
  }
  @v5_shader.sha256_string_hex(buf.to_string())
}

///|
/// `SWBP-001`–`SWBP-026`, `SWBP-032`: Validates one committed camera snapshot,
/// computes exact rational transforms, phases, and chunk windows, stages every
/// pool update transactionally, and publishes the sorted frame plan. On any
/// error, `self.active_plan` and all chunk pools remain completely unchanged.
pub fn ParallaxPlanner::commit_frame(
  self : ParallaxPlanner,
  snapshot : ParallaxCameraSnapshot,
  sky_lut : SkyRowLut,
) -> Result[ParallaxFramePlan, ParallaxError] {
  // Validate v5 frame authority & monotonicity
  match @v5_render.validate_frame_input(snapshot.frame) {
    Err(_) => return Err(InvalidFrameInput("v5_render frame validation failed"))
    Ok(_) => ()
  }
  if snapshot.frame.scene_ticket < self.last_scene_ticket {
    return Err(
      StaleFrameRevision(
        expected_min=self.last_scene_ticket,
        actual=snapshot.frame.scene_ticket,
      ),
    )
  }
  if snapshot.frame.renderer_generation < self.last_renderer_generation {
    return Err(
      StaleRendererGeneration(
        expected_min=self.last_renderer_generation,
        actual=snapshot.frame.renderer_generation,
      ),
    )
  }
  if snapshot.viewport.css_width <= 0 ||
    snapshot.viewport.css_height <= 0 ||
    snapshot.viewport.backing_width <= 0 ||
    snapshot.viewport.backing_height <= 0 ||
    !is_finite_double(snapshot.viewport.dpr) ||
    snapshot.viewport.dpr <= 0.0 {
    return Err(
      InvalidDimension(
        layer_id="",
        field="viewport",
        value=snapshot.viewport.backing_width.to_int(),
      ),
    )
  }
  match snapshot.haze_strength_override {
    Some(s) =>
      if !is_finite_double(s) {
        return Err(NonFiniteInput(field="haze_strength_override"))
      }
    None => ()
  }
  if !snapshot.zoom.is_positive() {
    return Err(InvalidZoom(reason="camera zoom must be strictly positive"))
  }

  let view_w = Rational::from_int(snapshot.viewport.css_width.to_int())
  let view_h = Rational::from_int(snapshot.viewport.css_height.to_int())
  let dpr = snapshot.viewport.dpr

  // Phase 1: Pure validation & planning for every layer (no mutation yet)
  let placements : Array[ParallaxLayerPlacement] = []
  let pending_windows : Array[(String, Int, Int, ParallaxMode)] = []

  for layer in self.layers {
    let (grow, layer_scale) = match
      compute_zoom_growth(layer.layer_id, snapshot.zoom, layer.scroll_x) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    let (pivot_x, vis_left_x, vis_right_x) = match
      compute_axis_visible_interval(
        layer.layer_id,
        snapshot.center_x,
        view_w,
        layer.scroll_x,
        grow,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let (pivot_y, vis_top_y, vis_bottom_y) = match
      compute_axis_visible_interval(
        layer.layer_id,
        snapshot.center_y,
        view_h,
        layer.scroll_y,
        grow,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let vis_w = vis_right_x.sub(vis_left_x)
    let (layer_origin_x, screen_offset_x) = compute_layer_origin_and_screen_offset(
      snapshot.center_x,
      view_w,
      layer.scroll_x,
    )
    let (layer_origin_y, screen_offset_y) = compute_layer_origin_and_screen_offset(
      snapshot.center_y,
      view_h,
      layer.scroll_y,
    )

    // SWBP-005: Keep displacement at backing/screen resolution without snapping to art pixels
    let backing_offset_x = screen_offset_x.to_double() * dpr
    let backing_offset_y = screen_offset_y.to_double() * dpr

    let mut phase_x_q = bi_zero
    let mut phase_x_r = Rational::zero()
    let mut phase_y_q = bi_zero
    let mut phase_y_r = Rational::zero()
    let mut chunk_first : Int? = None
    let mut chunk_last : Int? = None
    let mut cap_bound : Int? = None
    let mut repeat_spans_x : Int? = None

    match layer.mode {
      Anchored => ()
      Repeat(period_x~, period_y~, repeat_x~, repeat_y~, spare_copies~) => {
        if repeat_x {
          match euclidean_phase_rational(vis_left_x, BigInt::from_int(period_x)) {
            Err(e) => return Err(e)
            Ok((q, r)) => {
              phase_x_q = q
              phase_x_r = r
            }
          }
          let tiles_needed = match vis_w.div(Rational::from_int(period_x)) {
            Ok(q) => q.ceil_bigint().to_int()
            Err(e) => return Err(e)
          }
          repeat_spans_x = Some(tiles_needed + 1 + 2 * spare_copies)
        }
        if repeat_y {
          match
            euclidean_phase_rational(
              vis_top_y.add(layer.vertical_offset_px),
              BigInt::from_int(period_y),
            ) {
            Err(e) => return Err(e)
            Ok((q, r)) => {
              phase_y_q = q
              phase_y_r = r
            }
          }
        }
      }
      StripChunks(strip_w~, chunk_w~, ahead~, repeat_y~, period_y~) => {
        match euclidean_phase_rational(vis_left_x, BigInt::from_int(strip_w)) {
          Err(e) => return Err(e)
          Ok((q, r)) => {
            phase_x_q = q
            phase_x_r = r
          }
        }
        if repeat_y {
          match
            euclidean_phase_rational(
              vis_top_y.add(layer.vertical_offset_px),
              BigInt::from_int(period_y),
            ) {
            Err(e) => return Err(e)
            Ok((q, r)) => {
              phase_y_q = q
              phase_y_r = r
            }
          }
        }
        let (first, last) = match
          compute_inclusive_chunk_window(
            layer.layer_id,
            vis_left_x,
            vis_w,
            chunk_w,
            ahead,
          ) {
          Ok(w) => w
          Err(e) => return Err(e)
        }
        let pool = match self.chunk_pools.get(layer.layer_id) {
          Some(p) => p
          None =>
            return Err(
              CapacityExceeded(layer_id=layer.layer_id, needed=0, capacity=0),
            )
        }
        if !check_window_fits_capacity(first, last, pool.max_capacity) {
          return Err(
            CapacityExceeded(
              layer_id=layer.layer_id,
              needed=last - first + 1,
              capacity=pool.max_capacity,
            ),
          )
        }
        chunk_first = Some(first)
        chunk_last = Some(last)
        cap_bound = Some(pool.max_capacity)
        pending_windows.push((layer.layer_id, first, last, layer.mode))
      }
      SparseChunks(chunk_w~, ahead~, ..) => {
        match euclidean_phase_rational(vis_left_x, BigInt::from_int(chunk_w)) {
          Err(e) => return Err(e)
          Ok((q, r)) => {
            phase_x_q = q
            phase_x_r = r
          }
        }
        let (first, last) = match
          compute_inclusive_chunk_window(
            layer.layer_id,
            vis_left_x,
            vis_w,
            chunk_w,
            ahead,
          ) {
          Ok(w) => w
          Err(e) => return Err(e)
        }
        let pool = match self.chunk_pools.get(layer.layer_id) {
          Some(p) => p
          None =>
            return Err(
              CapacityExceeded(layer_id=layer.layer_id, needed=0, capacity=0),
            )
        }
        if !check_window_fits_capacity(first, last, pool.max_capacity) {
          return Err(
            CapacityExceeded(
              layer_id=layer.layer_id,
              needed=last - first + 1,
              capacity=pool.max_capacity,
            ),
          )
        }
        chunk_first = Some(first)
        chunk_last = Some(last)
        cap_bound = Some(pool.max_capacity)
        pending_windows.push((layer.layer_id, first, last, layer.mode))
      }
    }

    let skip_draw = !layer.haze.has_visible_art
    placements.push({
      layer_id: layer.layer_id,
      plane: layer.plane,
      z_order: layer.z_order,
      authored_ordinal: layer.authored_ordinal,
      grow_exact: grow,
      layer_scale_exact: layer_scale,
      pivot_x,
      pivot_y,
      visible_left_x: vis_left_x,
      visible_right_x: vis_right_x,
      visible_top_y: vis_top_y,
      visible_bottom_y: vis_bottom_y,
      layer_origin_x,
      layer_origin_y,
      screen_offset_x,
      screen_offset_y,
      backing_offset_x,
      backing_offset_y,
      phase_x_q,
      phase_x_r,
      phase_y_q,
      phase_y_r,
      chunk_first,
      chunk_last,
      window_capacity_bound: cap_bound,
      repeat_span_count_x: repeat_spans_x,
      skip_draw,
    })
  }

  // Phase 2: Two-stage atomic pool reconciliation (pre-check all pools before mutating any)
  for item in pending_windows {
    let (lid, first, last, _) = item
    match self.chunk_pools.get(lid) {
      Some(pool) =>
        match pool.can_stage_window(first, last) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      None => ()
    }
  }
  for item in pending_windows {
    let (lid, first, last, mode) = item
    match self.chunk_pools.get(lid) {
      Some(pool) =>
        match reconcile_chunk_window(pool, first, last, mode) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      None => ()
    }
  }

  // Phase 3: Emit viewport-local GPU draw records in sorted back-to-front order
  let draws : Array[ParallaxDrawRecord] = []
  let view_w_f = snapshot.viewport.css_width.to_double()
  let view_h_f = snapshot.viewport.css_height.to_double()
  let mut li = 0
  while li < self.layers.length() {
    let layer = self.layers[li]
    let place = placements[li]
    li += 1
    if place.skip_draw {
      continue
    }
    let bypass = layer.bypass_haze || layer.plane == Gameplay
    let eff_strength = if bypass {
      0.0
    } else {
      match snapshot.haze_strength_override {
        Some(s) => s
        None => layer.haze.strength
      }
    }
    let eff_mode = if bypass { Disabled } else { layer.haze.mode }
    let grow_f = place.grow_exact.to_double()

    match layer.mode {
      Anchored => {
        let local_x = -place.visible_left_x.to_double() * grow_f
        let local_y = (-place.visible_top_y.to_double() +
          layer.vertical_offset_px.to_double()) *
          grow_f
        let draw_w = view_w_f
        let draw_h = view_h_f
        let ubo = match
          pack_parallax_layer_ubo(
            local_x,
            local_y,
            draw_w,
            draw_h,
            0.0,
            0.0,
            1.0,
            1.0,
            layer.haze.amount,
            layer.haze.mist,
            eff_strength,
            eff_mode,
            layer.haze.art_top,
            layer.haze.art_bottom,
            layer.haze.art_height,
            0,
          ) {
          Ok(b) => b
          Err(e) => return Err(e)
        }
        draws.push({
          layer_id: layer.layer_id,
          asset_id: layer.asset_id,
          asset_sha256: layer.asset_sha256,
          plane: layer.plane,
          z_order: layer.z_order,
          authored_ordinal: layer.authored_ordinal,
          art_scale: layer.art_scale,
          viewport_local_x: Float::from_double(local_x),
          viewport_local_y: Float::from_double(local_y),
          draw_width: Float::from_double(draw_w),
          draw_height: Float::from_double(draw_h),
          uv_offset_x: Float::from_double(0.0),
          uv_offset_y: Float::from_double(0.0),
          uv_scale_x: Float::from_double(1.0),
          uv_scale_y: Float::from_double(1.0),
          repeat_x: false,
          repeat_y: false,
          haze_mode: eff_mode,
          haze_amount: Float::from_double(layer.haze.amount),
          haze_mist: Float::from_double(layer.haze.mist),
          haze_strength: Float::from_double(eff_strength),
          art_top: layer.haze.art_top,
          art_bottom: layer.haze.art_bottom,
          art_height: layer.haze.art_height,
          atlas_offset_y: layer.haze.atlas_offset_y,
          chunk_idx: None,
          sparse_variant: None,
          layer_ubo_bytes: ubo,
        })
      }
      Repeat(period_x~, period_y~, repeat_x~, repeat_y~, ..) => {
        let uv_off_x = if repeat_x {
          place.phase_x_r.to_double() / period_x.to_double()
        } else {
          0.0
        }
        let uv_scale_x = if repeat_x {
          (view_w_f / grow_f) / period_x.to_double()
        } else {
          1.0
        }
        let uv_off_y = if repeat_y {
          place.phase_y_r.to_double() / period_y.to_double()
        } else {
          0.0
        }
        let uv_scale_y = if repeat_y {
          (view_h_f / grow_f) / period_y.to_double()
        } else {
          1.0
        }
        let rflags = (if repeat_x { 1 } else { 0 }) |
          (if repeat_y { 2 } else { 0 })
        let local_y = if repeat_y {
          0.0
        } else {
          layer.vertical_offset_px.to_double() * grow_f
        }
        let draw_h = if repeat_y {
          view_h_f
        } else {
          layer.art_height.to_double() * layer.art_scale.to_double() * grow_f
        }
        let ubo = match
          pack_parallax_layer_ubo(
            0.0,
            local_y,
            view_w_f,
            draw_h,
            uv_off_x,
            uv_off_y,
            uv_scale_x,
            uv_scale_y,
            layer.haze.amount,
            layer.haze.mist,
            eff_strength,
            eff_mode,
            layer.haze.art_top,
            layer.haze.art_bottom,
            layer.haze.art_height,
            rflags,
          ) {
          Ok(b) => b
          Err(e) => return Err(e)
        }
        draws.push({
          layer_id: layer.layer_id,
          asset_id: layer.asset_id,
          asset_sha256: layer.asset_sha256,
          plane: layer.plane,
          z_order: layer.z_order,
          authored_ordinal: layer.authored_ordinal,
          art_scale: layer.art_scale,
          viewport_local_x: Float::from_double(0.0),
          viewport_local_y: Float::from_double(local_y),
          draw_width: Float::from_double(view_w_f),
          draw_height: Float::from_double(draw_h),
          uv_offset_x: Float::from_double(uv_off_x),
          uv_offset_y: Float::from_double(uv_off_y),
          uv_scale_x: Float::from_double(uv_scale_x),
          uv_scale_y: Float::from_double(uv_scale_y),
          repeat_x,
          repeat_y,
          haze_mode: eff_mode,
          haze_amount: Float::from_double(layer.haze.amount),
          haze_mist: Float::from_double(layer.haze.mist),
          haze_strength: Float::from_double(eff_strength),
          art_top: layer.haze.art_top,
          art_bottom: layer.haze.art_bottom,
          art_height: layer.haze.art_height,
          atlas_offset_y: layer.haze.atlas_offset_y,
          chunk_idx: None,
          sparse_variant: None,
          layer_ubo_bytes: ubo,
        })
      }
      StripChunks(strip_w~, chunk_w~, repeat_y~, period_y~, ..) => {
        let first = place.chunk_first.unwrap_or(0)
        let last = place.chunk_last.unwrap_or(-1)
        let mut cidx = first
        while cidx <= last {
          let (_, _, strip_off) = match
            strip_chunk_offset_exact(
              layer.layer_id,
              BigInt::from_int(cidx),
              strip_w,
              chunk_w,
            ) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          // Viewport-local position reduced in exact rational before float cast
          let chunk_world_x = Rational::from_bigint(
            BigInt::from_int(cidx) * BigInt::from_int(chunk_w),
          )
          let local_x = chunk_world_x
            .sub(place.visible_left_x)
            .to_double() *
            grow_f
          let draw_w = chunk_w.to_double() * grow_f
          let local_y = if repeat_y {
            0.0
          } else {
            layer.vertical_offset_px.to_double() * grow_f
          }
          let draw_h = if repeat_y {
            view_h_f
          } else {
            layer.art_height.to_double() * layer.art_scale.to_double() * grow_f
          }
          let uv_off_x = strip_off.to_double() / strip_w.to_double()
          let uv_scale_x = chunk_w.to_double() / strip_w.to_double()
          let uv_off_y = if repeat_y {
            place.phase_y_r.to_double() / period_y.to_double()
          } else {
            0.0
          }
          let uv_scale_y = if repeat_y {
            (view_h_f / grow_f) / period_y.to_double()
          } else {
            1.0
          }
          let rflags = if repeat_y { 2 } else { 0 }
          let ubo = match
            pack_parallax_layer_ubo(
              local_x,
              local_y,
              draw_w,
              draw_h,
              uv_off_x,
              uv_off_y,
              uv_scale_x,
              uv_scale_y,
              layer.haze.amount,
              layer.haze.mist,
              eff_strength,
              eff_mode,
              layer.haze.art_top,
              layer.haze.art_bottom,
              layer.haze.art_height,
              rflags,
            ) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          draws.push({
            layer_id: layer.layer_id,
            asset_id: layer.asset_id,
            asset_sha256: layer.asset_sha256,
            plane: layer.plane,
            z_order: layer.z_order,
            authored_ordinal: layer.authored_ordinal,
            art_scale: layer.art_scale,
            viewport_local_x: Float::from_double(local_x),
            viewport_local_y: Float::from_double(local_y),
            draw_width: Float::from_double(draw_w),
            draw_height: Float::from_double(draw_h),
            uv_offset_x: Float::from_double(uv_off_x),
            uv_offset_y: Float::from_double(uv_off_y),
            uv_scale_x: Float::from_double(uv_scale_x),
            uv_scale_y: Float::from_double(uv_scale_y),
            repeat_x: false,
            repeat_y,
            haze_mode: eff_mode,
            haze_amount: Float::from_double(layer.haze.amount),
            haze_mist: Float::from_double(layer.haze.mist),
            haze_strength: Float::from_double(eff_strength),
            art_top: layer.haze.art_top,
            art_bottom: layer.haze.art_bottom,
            art_height: layer.haze.art_height,
            atlas_offset_y: layer.haze.atlas_offset_y,
            chunk_idx: Some(cidx),
            sparse_variant: None,
            layer_ubo_bytes: ubo,
          })
          cidx += 1
        }
      }
      SparseChunks(chunk_w~, seed~, density_num~, density_den~, variant_count~, ..) => {
        let first = place.chunk_first.unwrap_or(0)
        let last = place.chunk_last.unwrap_or(-1)
        let mut cidx = first
        while cidx <= last {
          // SWBP-019: Empty sparse slots emit NO draw record and hold NO sprite
          match
            deterministic_sparse_piece(
              layer.layer_id,
              seed,
              cidx,
              density_num,
              density_den,
              variant_count,
            ) {
            Empty => ()
            Piece(variant~) => {
              let chunk_world_x = Rational::from_bigint(
                BigInt::from_int(cidx) * BigInt::from_int(chunk_w),
              )
              let local_x = chunk_world_x
                .sub(place.visible_left_x)
                .to_double() *
                grow_f
              let draw_w = chunk_w.to_double() * grow_f
              let local_y = layer.vertical_offset_px.to_double() * grow_f
              let draw_h = layer.art_height.to_double() *
                layer.art_scale.to_double() *
                grow_f
              let ubo = match
                pack_parallax_layer_ubo(
                  local_x,
                  local_y,
                  draw_w,
                  draw_h,
                  0.0,
                  0.0,
                  1.0,
                  1.0,
                  layer.haze.amount,
                  layer.haze.mist,
                  eff_strength,
                  eff_mode,
                  layer.haze.art_top,
                  layer.haze.art_bottom,
                  layer.haze.art_height,
                  0,
                ) {
                Ok(b) => b
                Err(e) => return Err(e)
              }
              draws.push({
                layer_id: layer.layer_id,
                asset_id: layer.asset_id,
                asset_sha256: layer.asset_sha256,
                plane: layer.plane,
                z_order: layer.z_order,
                authored_ordinal: layer.authored_ordinal,
                art_scale: layer.art_scale,
                viewport_local_x: Float::from_double(local_x),
                viewport_local_y: Float::from_double(local_y),
                draw_width: Float::from_double(draw_w),
                draw_height: Float::from_double(draw_h),
                uv_offset_x: Float::from_double(0.0),
                uv_offset_y: Float::from_double(0.0),
                uv_scale_x: Float::from_double(1.0),
                uv_scale_y: Float::from_double(1.0),
                repeat_x: false,
                repeat_y: false,
                haze_mode: eff_mode,
                haze_amount: Float::from_double(layer.haze.amount),
                haze_mist: Float::from_double(layer.haze.mist),
                haze_strength: Float::from_double(eff_strength),
                art_top: layer.haze.art_top,
                art_bottom: layer.haze.art_bottom,
                art_height: layer.haze.art_height,
                atlas_offset_y: layer.haze.atlas_offset_y,
                chunk_idx: Some(cidx),
                sparse_variant: Some(variant),
                layer_ubo_bytes: ubo,
              })
            }
          }
          cidx += 1
        }
      }
    }
  }

  let plan_digest = compute_plan_digest(
    snapshot,
    sky_lut.lut_sha256,
    placements,
    draws,
  )
  let plan : ParallaxFramePlan = {
    schema_version: PARALLAX_SCHEMA_VERSION,
    snapshot,
    sky_lut_sha256: sky_lut.lut_sha256,
    placements,
    draws,
    plan_digest_sha256: plan_digest,
  }
  self.last_scene_ticket = snapshot.frame.scene_ticket
  self.last_renderer_generation = snapshot.frame.renderer_generation
  self.active_plan = Some(plan)
  Ok(plan)
}

///|
/// `SWBP-045` / `SWBP-046`: Binds a live browser parallax verification receipt
/// to the current candidate tree and renderer generation via `v5_render`.
/// Refuses stale generation, mismatched tree, or upgrading software/static
/// fallback execution to a hardware WebGPU pass.
pub fn admit_parallax_browser_evidence(
  active_plan : ParallaxFramePlan,
  observed_generation : Int32,
  adapter_obs : @v5_render.HardwareAdapterObservation,
  require_hardware_webgpu : Bool,
  receipt_req : @v5_render.ReceiptAttachmentRequest,
) -> Result[(@v5_render.BackendExecutionClass, @v5_render.AdmittedEvidenceRecord), ParallaxError] {
  if observed_generation != active_plan.snapshot.frame.renderer_generation {
    return Err(
      StaleRendererGeneration(
        expected_min=active_plan.snapshot.frame.renderer_generation,
        actual=observed_generation,
      ),
    )
  }
  if receipt_req.candidate_tree != active_plan.snapshot.frame.tree ||
    receipt_req.receipt_tree != active_plan.snapshot.frame.tree {
    return Err(
      EvidenceGateRejected("receipt tree does not match committed frame tree"),
    )
  }
  let exec_class = @v5_render.classify_backend_execution(adapter_obs)
  if require_hardware_webgpu && exec_class != @v5_render.HardwareWebGPU {
    return Err(
      EvidenceGateRejected(
        "backend execution class " +
        exec_class.label() +
        " cannot claim HardwareWebGPU",
      ),
    )
  }
  if exec_class == @v5_render.StaticCheckpoint ||
    exec_class == @v5_render.Unknown ||
    exec_class == @v5_render.Unsupported {
    if receipt_req.claimed_verdict == @v5_render.Passed ||
      receipt_req.claimed_verdict == @v5_render.Proved {
      return Err(
        EvidenceGateRejected(
          "non-live backend execution class " +
          exec_class.label() +
          " cannot claim live pixel pass",
        ),
      )
    }
  }
  match @v5_render.admit_evidence_receipt(receipt_req) {
    Err(_) => Err(EvidenceGateRejected("v5_render evidence admission rejected"))
    Ok(admitted) => Ok((exec_class, admitted))
  }
}
