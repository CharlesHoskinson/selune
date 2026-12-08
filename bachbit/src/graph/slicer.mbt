///|
/// Sample-accurate event payload delivered at an exact timeline frame.
#derive(Debug, Eq)
pub(all) enum EventPayload {
  NoteOn(
    note~ : Int32,
    channel~ : Int32,
    velocity~ : Double,
    freq_hz~ : Double,
    duration_frames~ : Int64,
    release_frames~ : Int32,
    priority~ : PriorityClass,
    cut_group~ : Int32,
    pan~ : Double,
  )
  NoteOff(note~ : Int32, channel~ : Int32)
  ParamChange(node_key~ : NodeKey, param_id~ : Int32, value~ : Double)
}

///|
/// Timestamped musical or control event bound to an exact sample frame.
#derive(Debug, Eq)
pub(all) struct TimedEvent {
  frame : Int64
  payload : EventPayload
}

///|
/// One contiguous sub-block slice produced by `BlockSlicer`.
#derive(Debug, Eq)
pub(all) struct SliceSpan {
  offset : Int32
  frames : Int32
  start_frame : Int64
  event_start : Int32
  event_end : Int32
}

///|
/// Sample-accurate mid-block event slicer splitting host blocks (1..1024 frames) at exact offsets.
pub struct BlockSlicer {
  priv max_block_frames : Int32
}

///|
pub fn BlockSlicer::new(max_block_frames? : Int32 = 1024) -> BlockSlicer raise GraphError {
  guard max_block_frames >= 1 && max_block_frames <= 4096 else {
    raise GraphError::InvalidBuffer
  }
  { max_block_frames, }
}

///|
pub fn BlockSlicer::max_block_frames(self : BlockSlicer) -> Int32 {
  self.max_block_frames
}

///|
/// Partition `[block_start, block_start + block_frames)` at every `TimedEvent` boundary.
/// Assumes `events` is sorted ascending by `frame`. Events before `block_start` are skipped,
/// events at or past `block_end` are left for future blocks, and simultaneous events coalesce.
pub fn BlockSlicer::slice_block(
  self : BlockSlicer,
  block_start : Int64,
  block_frames : Int32,
  events : Array[TimedEvent],
) -> Array[SliceSpan] raise GraphError {
  guard block_frames >= 1 && block_frames <= self.max_block_frames else {
    raise GraphError::InvalidBuffer
  }
  let block_end = block_start + block_frames.to_int64()
  let n_ev = events.length()
  let mut cursor = 0
  while cursor < n_ev && events[cursor].frame < block_start {
    cursor = cursor + 1
  }
  let spans : Array[SliceSpan] = []
  let mut pos : Int32 = 0
  while pos < block_frames {
    let cur_frame = block_start + pos.to_int64()
    // Collect all events landing exactly on `cur_frame`.
    let ev_start = cursor
    while cursor < n_ev && events[cursor].frame == cur_frame {
      cursor = cursor + 1
    }
    let ev_end = cursor
    // Advance until the next event inside this block (or end of block).
    let next_pos = if cursor < n_ev && events[cursor].frame < block_end {
      (events[cursor].frame - block_start).to_int()
    } else {
      block_frames
    }
    let slice_len = next_pos - pos
    spans.push({
      offset: pos,
      frames: slice_len,
      start_frame: cur_frame,
      event_start: ev_start,
      event_end: ev_end,
    })
    pos = next_pos
  }
  spans
}

///|
/// Render an entire stereo timeline of `total_frames` in host chunks of `block_size` using
/// `BlockSlicer` and `VoicePool`, ensuring sample-accurate mid-block onset execution.
pub fn render_timeline_sliced(
  pool : VoicePool,
  slicer : BlockSlicer,
  events : Array[TimedEvent],
  total_frames~ : Int32,
  block_size~ : Int32,
) -> (FixedArray[Double], FixedArray[Double]) raise GraphError {
  guard total_frames >= 0 &&
    block_size >= 1 &&
    block_size <= slicer.max_block_frames() else {
    raise GraphError::InvalidBuffer
  }
  let out_l = FixedArray::make(total_frames, 0.0)
  let out_r = FixedArray::make(total_frames, 0.0)
  let mut frame_pos : Int32 = 0
  while frame_pos < total_frames {
    let rem = total_frames - frame_pos
    let cur_block = if rem < block_size { rem } else { block_size }
    let block_start = frame_pos.to_int64()
    let spans = slicer.slice_block(block_start, cur_block, events)
    for span in spans {
      for ei in span.event_start..<span.event_end {
        match events[ei].payload {
          EventPayload::NoteOn(
            note~,
            channel~,
            velocity~,
            freq_hz~,
            duration_frames~,
            release_frames~,
            priority~,
            cut_group~,
            pan~,
          ) => {
            let _ = pool.note_on(
              frame=span.start_frame,
              note~,
              channel~,
              velocity~,
              freq_hz~,
              duration_frames~,
              release_frames~,
              priority~,
              cut_group~,
              pan~,
            )
          }
          EventPayload::NoteOff(note~, channel~) =>
            pool.note_off(frame=span.start_frame, note~, channel~)
          EventPayload::ParamChange(..) => ()
        }
      }
      pool.render_slice(
        start_frame=span.start_frame,
        out_left=out_l,
        out_right=out_r,
        offset=frame_pos + span.offset,
        frames=span.frames,
      )
    }
    frame_pos = frame_pos + cur_block
  }
  (out_l, out_r)
}
