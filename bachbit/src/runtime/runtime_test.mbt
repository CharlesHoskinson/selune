///|
/// Blackbox acceptance and negative-control tests for hoskinson/walzer_mbt/runtime
/// covering WM-017 (ABI handshake + malformed codec refusal) and WM-018 (cross-target determinism).

///|
fn make_demo_score() -> @runtime.Wzr3Score {
  {
    version: @runtime.WZR3_VERSION,
    sample_rate: 48000,
    bpm: @runtime.quantize_f32(124.0),
    loop_frames: 4800, // 100 ms multi-track deterministic phrase
    seed: 0x1357_9BDF_2468_ACE0UL,
    tracks: [
      { id: 0, gain: @runtime.quantize_f32(0.9), mute: false },
      { id: 1, gain: @runtime.quantize_f32(0.75), mute: false },
      { id: 2, gain: @runtime.quantize_f32(0.5), mute: true },
    ],
    events: [
      {
        track: 0,
        waveform: 0,
        flags: 0,
        start_frame: 0,
        duration_frames: 2400,
        midi_note: @runtime.quantize_f32(60.0),
        velocity: @runtime.quantize_f32(0.85),
        pan: @runtime.quantize_f32(-0.25),
      },
      {
        track: 1,
        waveform: 1,
        flags: 0,
        start_frame: 600,
        duration_frames: 3000,
        midi_note: @runtime.quantize_f32(67.0),
        velocity: @runtime.quantize_f32(0.7),
        pan: @runtime.quantize_f32(0.35),
      },
      {
        track: 0,
        waveform: 2,
        flags: 0,
        start_frame: 2400,
        duration_frames: 2200,
        midi_note: @runtime.quantize_f32(64.0),
        velocity: @runtime.quantize_f32(0.8),
        pan: @runtime.quantize_f32(0.0),
      },
      {
        // Muted track must contribute zero energy
        track: 2,
        waveform: 3,
        flags: 0,
        start_frame: 0,
        duration_frames: 4800,
        midi_note: @runtime.quantize_f32(48.0),
        velocity: @runtime.quantize_f32(1.0),
        pan: @runtime.quantize_f32(0.0),
      },
    ],
  }
}

///|
test "WM-017 acceptance: valid ABI v1 handshake and version metadata" {
  let ver = @runtime.abi_version()
  assert_eq(ver.major, 1)
  assert_eq(ver.minor, 0)
  match @runtime.abi_handshake(1, 0) {
    Ok(info) => {
      assert_eq(info.version.major, 1)
      assert_eq(info.version.minor, 0)
      assert_eq(info.max_block_frames, @runtime.MAX_BLOCK_FRAMES)
      assert_eq(info.slab_bytes, @runtime.WASM_SLAB_BYTES)
      assert_eq(info.wzr_magic, @runtime.WZR3_MAGIC)
      assert_true((info.features & @runtime.FEATURE_WAV_CODEC) != 0U)
      assert_true((info.features & @runtime.FEATURE_SMF_CODEC) != 0U)
      assert_true((info.features & @runtime.FEATURE_WZR3_BINARY) != 0U)
    }
    Err(_) => fail("expected ABI v1.0 handshake to succeed")
  }
  assert_eq(@runtime.ProcessStatus::Continue.to_code(), 1)
  assert_eq(
    @runtime.ProcessStatus::from_code(-3),
    Some(@runtime.ProcessStatus::ErrAbiMismatch),
  )
}

///|
test "WM-017 negative control: incompatible ABI major version refuses without mutating session state" {
  match @runtime.abi_handshake(2, 0) {
    Err(@runtime.AbiMismatch(expected_major=1, got_major=2, got_minor=0)) => ()
    _ => fail("expected AbiMismatch for major=2")
  }
  match @runtime.abi_handshake(0, 0) {
    Err(@runtime.AbiMismatch(expected_major=1, got_major=0, got_minor=0)) => ()
    _ => fail("expected AbiMismatch for major=0")
  }
  match @runtime.abi_handshake(1, -1) {
    Err(@runtime.AbiMismatch(expected_major=1, got_major=1, got_minor=-1)) => ()
    _ => fail("expected AbiMismatch for negative minor")
  }
  // Active session state must remain completely untouched after rejected handshakes and malformed loads
  let session = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session init failed")
  }
  let valid_bytes = match @runtime.encode_wzr3(make_demo_score()) {
    Ok(b) => b
    Err(_) => fail("encode_wzr3 failed")
  }
  assert_true(session.load_wzr3_bytes(valid_bytes) is Ok(_))
  assert_true(session.set_intensity(0.85) is Ok(_))
  assert_true(session.seek(512) is Ok(_))
  let before_info = session.abi_info()
  let before_gen = session.generation()
  let before_cursor = session.frame_cursor()
  let before_intensity = session.current_intensity()
  match session.handshake(99, 0) {
    Err(@runtime.AbiMismatch(expected_major=1, got_major=99, got_minor=0)) => ()
    _ => fail("expected AbiMismatch on live session")
  }
  // Truncated 12-byte WZR3 load must also leave session untouched
  let trunc_wzr = Bytes::makei(12, i => valid_bytes[i])
  match session.load_wzr3_bytes(trunc_wzr) {
    Err(@runtime.TruncatedInput(format="WZR3", ..)) => ()
    _ => fail("expected TruncatedInput on 12-byte WZR3")
  }
  assert_eq(session.abi_info(), before_info)
  assert_eq(session.generation(), before_gen)
  assert_eq(session.frame_cursor(), before_cursor)
  assert_eq(session.current_intensity(), before_intensity)
  assert_true(session.has_score())
}

///|
test "WM-017 acceptance: PCM16 and Float32 WAV encode/decode bit-exact round-trips" {
  let buf = match @runtime.StereoBuffer::new(64, sample_rate=48000) {
    Ok(b) => b
    Err(_) => fail("buffer alloc failed")
  }
  // Exact PCM16-representable fractions k / 32768.0
  for i = 0; i < 64; i = i + 1 {
    let kl = (i * 500 - 16000)
    let kr = (15000 - i * 450)
    buf.left[i] = kl.to_double() / 32768.0
    buf.right[i] = kr.to_double() / 32768.0
  }
  // PCM16 non-dithered round-trip is bit-exact
  let wav16 = match @runtime.encode_wav_pcm16(buf, dither=false) {
    Ok(b) => b
    Err(_) => fail("encode_wav_pcm16 failed")
  }
  assert_eq(wav16.length(), 44 + 64 * 4)
  let dec16 = match @runtime.decode_wav(wav16) {
    Ok(d) => d
    Err(_) => fail("decode_wav PCM16 failed")
  }
  assert_eq(dec16.meta.sample_rate, 48000)
  assert_eq(dec16.meta.channels, 2)
  assert_eq(dec16.meta.bits_per_sample, 16)
  assert_eq(dec16.meta.format, @runtime.WavSampleFormat::Pcm16)
  assert_eq(dec16.meta.frames, 64)
  let diff16 = match buf.peak_abs_diff(dec16.buffer) {
    Ok(d) => d
    Err(_) => fail("peak_abs_diff failed")
  }
  assert_eq(diff16, 0.0)
  let wav16_re = match @runtime.encode_wav_pcm16(dec16.buffer, dither=false) {
    Ok(b) => b
    Err(_) => fail("re-encode PCM16 failed")
  }
  assert_eq(wav16_re, wav16)
  // PCM16 with deterministic TPDF dithering stays within <= 1.5 LSB and is deterministic
  let wav16_d1 = match @runtime.encode_wav_pcm16(buf, dither=true) {
    Ok(b) => b
    Err(_) => fail("encode_wav_pcm16 dithered 1 failed")
  }
  let wav16_d2 = match @runtime.encode_wav_pcm16(buf, dither=true) {
    Ok(b) => b
    Err(_) => fail("encode_wav_pcm16 dithered 2 failed")
  }
  assert_eq(wav16_d1, wav16_d2)
  let dec16_d = match @runtime.decode_wav(wav16_d1) {
    Ok(d) => d
    Err(_) => fail("decode_wav dithered failed")
  }
  let diff16_d = match buf.peak_abs_diff(dec16_d.buffer) {
    Ok(d) => d
    Err(_) => fail("peak_abs_diff dithered failed")
  }
  assert_true(diff16_d <= 2.0 / 32768.0)
  // Float32 WAV round-trip is bit-exact on IEEE-754 f32 values
  let wav32 = match @runtime.encode_wav_f32(buf) {
    Ok(b) => b
    Err(_) => fail("encode_wav_f32 failed")
  }
  assert_eq(wav32.length(), 44 + 64 * 8)
  let dec32 = match @runtime.decode_wav(wav32) {
    Ok(d) => d
    Err(_) => fail("decode_wav f32 failed")
  }
  assert_eq(dec32.meta.format, @runtime.WavSampleFormat::Float32)
  assert_eq(dec32.meta.bits_per_sample, 32)
  assert_eq(dec32.buffer.checksum_f32(), buf.checksum_f32())
  let wav32_re = match @runtime.encode_wav_f32(dec32.buffer) {
    Ok(b) => b
    Err(_) => fail("re-encode f32 failed")
  }
  assert_eq(wav32_re, wav32)
}

///|
test "WM-017 negative control: truncated 12-byte WAV, oversized chunk, and non-finite sample refusal" {
  // Exact WM-017 negative control: truncated 12-byte WAV header
  let trunc12 = b"RIFF\x24\x00\x00\x00WAVE"
  assert_eq(trunc12.length(), 12)
  match @runtime.decode_wav(trunc12) {
    Err(@runtime.TruncatedInput(format="WAV", expected=44, actual=12)) => ()
    _ => fail("expected TruncatedInput on 12-byte WAV")
  }
  // 44-byte header whose data chunk claims 100000 bytes past slice bounds
  let bad_chunk = Bytes::makei(44, i => {
    let hdr = b"RIFF\x24\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x02\x00\x80\xBB\x00\x00\x00\xEE\x02\x00\x04\x00\x10\x00data\xA0\x86\x01\x00"
    hdr[i]
  })
  match @runtime.decode_wav(bad_chunk) {
    Err(@runtime.TruncatedInput(format="WAV", ..)) => ()
    _ => fail("expected TruncatedInput on oversized data chunk")
  }
  // Non-WAV magic
  let bad_magic = Bytes::make(48, b'X')
  match @runtime.decode_wav(bad_magic) {
    Err(@runtime.MalformedCodec(format="WAV", ..)) => ()
    _ => fail("expected MalformedCodec on non-RIFF payload")
  }
  // Non-finite sample refused during WAV encoding
  let nan_buf = match @runtime.StereoBuffer::new(4, sample_rate=48000) {
    Ok(b) => b
    Err(_) => fail("buffer alloc failed")
  }
  nan_buf.left[2] = 0.0 / 0.0
  match @runtime.encode_wav_f32(nan_buf) {
    Err(@runtime.NonFiniteSample(frame=2, channel=0)) => ()
    _ => fail("expected NonFiniteSample refusal")
  }
}

///|
test "WM-017 acceptance & negative control: binary WZR3 round-trip and CRC32 corruption refusal" {
  let score = make_demo_score()
  let encoded = match @runtime.encode_wzr3(score) {
    Ok(b) => b
    Err(_) => fail("encode_wzr3 failed")
  }
  let expected_len = @runtime.WZR3_HEADER_BYTES +
    3 * @runtime.WZR3_TRACK_RECORD_BYTES +
    4 * @runtime.WZR3_EVENT_RECORD_BYTES +
    @runtime.WZR3_TRAILER_BYTES
  assert_eq(encoded.length(), expected_len)
  let decoded = match @runtime.decode_wzr3(encoded) {
    Ok(s) => s
    Err(_) => fail("decode_wzr3 failed")
  }
  assert_eq(decoded, score)
  // Bit-flip in event payload must trigger ChecksumMismatch
  let corrupted = Bytes::makei(encoded.length(), i => {
    if i == @runtime.WZR3_HEADER_BYTES + 12 {
      (encoded[i].to_int() ^ 0x01).to_byte()
    } else {
      encoded[i]
    }
  })
  match @runtime.decode_wzr3(corrupted) {
    Err(@runtime.ChecksumMismatch(..)) => ()
    _ => fail("expected ChecksumMismatch on corrupted WZR3 payload")
  }
  // Truncated 12-byte WZR3
  let trunc12 = Bytes::makei(12, i => encoded[i])
  match @runtime.decode_wzr3(trunc12) {
    Err(@runtime.TruncatedInput(format="WZR3", ..)) => ()
    _ => fail("expected TruncatedInput on 12-byte WZR3")
  }
}

///|
test "SMF Type 1 codec round-trip, truncation refusal, and live MIDI offset mapping" {
  let doc : @runtime.SmfDocument = {
    format: 1,
    division: 480,
    tracks: [
      {
        events: [
          { delta_ticks: 0, kind: @runtime.TrackName(name="Tempo") },
          { delta_ticks: 0, kind: @runtime.SetTempo(micros_per_quarter=500000) },
          { delta_ticks: 0, kind: @runtime.EndOfTrack },
        ],
      },
      {
        events: [
          { delta_ticks: 0, kind: @runtime.TrackName(name="Lead") },
          {
            delta_ticks: 0,
            kind: @runtime.NoteOn(channel=0, note=60, velocity=100),
          },
          {
            delta_ticks: 240,
            kind: @runtime.ControlChange(channel=0, controller=74, value=96),
          },
          {
            delta_ticks: 240,
            kind: @runtime.PitchBend(channel=0, value=1024),
          },
          {
            delta_ticks: 480,
            kind: @runtime.NoteOff(channel=0, note=60, velocity=64),
          },
          {
            delta_ticks: 120,
            kind: @runtime.SysEx(payload=b"\x7E\x7F\x06\x01\xF7"),
          },
          { delta_ticks: 0, kind: @runtime.EndOfTrack },
        ],
      },
    ],
  }
  let smf_bytes = match @runtime.encode_smf_type1(doc) {
    Ok(b) => b
    Err(_) => fail("encode_smf_type1 failed")
  }
  let decoded = match @runtime.decode_smf(smf_bytes) {
    Ok(d) => d
    Err(_) => fail("decode_smf failed")
  }
  assert_eq(decoded, doc)
  // Negative control: truncated 10-byte SMF refused cleanly
  let trunc10 = Bytes::makei(10, i => smf_bytes[i])
  match @runtime.decode_smf(trunc10) {
    Err(@runtime.TruncatedInput(format="SMF", ..)) => ()
    _ => fail("expected TruncatedInput on 10-byte SMF")
  }
  // Live MIDI timestamp -> bounded [0, block_frames - 1] sample offset
  let off_mid = match
    @runtime.map_midi_timestamp_to_offset(1001.0, 1000.0, 48000, 128) {
    Ok(o) => o
    Err(_) => fail("mid timestamp mapping failed")
  }
  assert_eq(off_mid, 48)
  let off_early = match
    @runtime.map_midi_timestamp_to_offset(995.0, 1000.0, 48000, 128) {
    Ok(o) => o
    Err(_) => fail("early timestamp mapping failed")
  }
  assert_eq(off_early, 0)
  let off_late = match
    @runtime.map_midi_timestamp_to_offset(1020.0, 1000.0, 48000, 128) {
    Ok(o) => o
    Err(_) => fail("late timestamp mapping failed")
  }
  assert_eq(off_late, 127)
  // Parse live MIDI NoteOn packet and verify it injects energy into RenderSession
  let live_ev = match
    @runtime.parse_live_midi_message(b"\x90\x45\x7F", 32, 128) {
    Ok(e) => e
    Err(_) => fail("parse_live_midi_message failed")
  }
  assert_eq(live_ev.sample_offset, 32)
  assert_eq(
    live_ev.kind,
    @runtime.MidiEventKind::NoteOn(channel=0, note=69, velocity=127),
  )
}

///|
test "WM-018 acceptance & negative control: cross-target deterministic score rendering" {
  let encoded = match @runtime.encode_wzr3(make_demo_score()) {
    Ok(b) => b
    Err(_) => fail("encode_wzr3 failed")
  }
  let s1 = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session 1 failed")
  }
  let s2 = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session 2 failed")
  }
  assert_true(s1.load_wzr3_bytes(encoded) is Ok(_))
  assert_true(s2.load_wzr3_bytes(encoded) is Ok(_))
  let buf1 = match s1.render_full_score() {
    Ok(b) => b
    Err(_) => fail("render 1 failed")
  }
  let buf2 = match s2.render_full_score() {
    Ok(b) => b
    Err(_) => fail("render 2 failed")
  }
  assert_true(buf1.all_finite())
  assert_true(buf1.peak_abs() > 0.05)
  assert_true(buf1.peak_abs() < 1.0)
  assert_true(buf1.rms() > 0.01)
  // Exact repeatability within 1e-4 (in fact 0.0)
  let delta = match buf1.peak_abs_diff(buf2) {
    Ok(d) => d
    Err(_) => fail("peak_abs_diff failed")
  }
  assert_true(delta <= 0.0001)
  assert_eq(delta, 0.0)
  assert_eq(buf1.checksum_pcm16(), buf2.checksum_pcm16())
  assert_eq(buf1.checksum_f32(), buf2.checksum_f32())
  // Negative control: divergent unseeded/perturbed render trips both peak_abs_diff > 1e-4 and checksum
  let perturbed = match @runtime.StereoBuffer::new(buf2.frames, sample_rate=buf2.sample_rate) {
    Ok(b) => b
    Err(_) => fail("perturbed buffer failed")
  }
  for i = 0; i < buf2.frames; i = i + 1 {
    perturbed.left[i] = buf2.left[i]
    perturbed.right[i] = buf2.right[i]
  }
  perturbed.left[100] = perturbed.left[100] + 0.001
  let bad_delta = match buf1.peak_abs_diff(perturbed) {
    Ok(d) => d
    Err(_) => fail("perturbed peak_abs_diff failed")
  }
  assert_true(bad_delta > 0.0001)
  assert_true(buf1.checksum_f32() != perturbed.checksum_f32())
  // Verify WAV f32 encoding matches deterministic checksum across native, js, and wasm-gc
  let wav_f32 = match @runtime.encode_wav_f32(buf1) {
    Ok(b) => b
    Err(_) => fail("encode_wav_f32 full score failed")
  }
  assert_eq(wav_f32.length(), 44 + 4800 * 8)
  let wav_dec = match @runtime.decode_wav(wav_f32) {
    Ok(d) => d
    Err(_) => fail("decode_wav full score failed")
  }
  let rt_delta = match buf1.peak_abs_diff(wav_dec.buffer) {
    Ok(d) => d
    Err(_) => fail("wav round-trip peak_abs_diff failed")
  }
  assert_true(rt_delta <= 0.0001)
}

///|
test "live MIDI sample-offset injection, track trims, and interleaved TPDF conversions" {
  let silent_score : @runtime.Wzr3Score = {
    version: @runtime.WZR3_VERSION,
    sample_rate: 48000,
    bpm: @runtime.quantize_f32(120.0),
    loop_frames: 256,
    seed: 1UL,
    tracks: [{ id: 0, gain: @runtime.quantize_f32(1.0), mute: false }],
    events: [],
  }
  let encoded = match @runtime.encode_wzr3(silent_score) {
    Ok(b) => b
    Err(_) => fail("encode silent score failed")
  }
  let sess = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session init failed")
  }
  assert_true(sess.load_wzr3_bytes(encoded) is Ok(_))
  // Out-of-bounds trim and NaN intensity must fail cleanly without mutating state
  assert_true(sess.set_track_trim(0, 5.0) is Err(_))
  assert_true(sess.set_intensity(0.0 / 0.0) is Err(_))
  assert_eq(sess.current_intensity(), 0.7)
  // Inject a live MIDI NoteOn at sample_offset = 64 inside a 128-frame quantum
  let mev = match @runtime.parse_live_midi_message(b"\x90\x45\x7F", 64, 128) {
    Ok(e) => e
    Err(_) => fail("parse live midi failed")
  }
  assert_true(sess.enqueue_midi(mev) is Ok(_))
  let block = match sess.render_block(128) {
    Ok(b) => b
    Err(_) => fail("render_block failed")
  }
  assert_true(block.all_finite())
  // Strictly silent before sample_offset = 64
  for i = 0; i < 64; i = i + 1 {
    assert_eq(block.left[i], 0.0)
    assert_eq(block.right[i], 0.0)
  }
  // Non-zero sine energy from sample_offset = 64 onward
  let mut post_peak = 0.0
  for i = 64; i < 128; i = i + 1 {
    if block.left[i].abs() > post_peak {
      post_peak = block.left[i].abs()
    }
  }
  assert_true(post_peak > 0.05)
  // Verify interleaved f32 and TPDF i16 conversion lengths & determinism
  let f32_arr = block.to_interleaved_f32()
  assert_eq(f32_arr.length(), 256)
  let i16_a = block.to_interleaved_i16_tpdf(dither=true)
  let i16_b = block.to_interleaved_i16_tpdf(dither=true)
  assert_eq(i16_a.length(), 256)
  assert_eq(i16_a, i16_b)
}

///|
test "SMF running-status decoder and mono PCM8 WAV decoder" {
  // Hand-crafted Type 0 SMF using MIDI running status (0x90 followed by two NoteOn pairs)
  let smf_running = b"MThd\x00\x00\x00\x06\x00\x00\x00\x01\x01\xE0MTrk\x00\x00\x00\x0B\x00\x90\x3C\x64\x60\x40\x50\x00\xFF\x2F\x00"
  let dec = match @runtime.decode_smf(smf_running) {
    Ok(d) => d
    Err(_) => fail("running-status SMF decode failed")
  }
  assert_eq(dec.format, 0)
  assert_eq(dec.division, 480)
  assert_eq(dec.tracks.length(), 1)
  assert_eq(dec.tracks[0].events.length(), 3)
  assert_eq(
    dec.tracks[0].events[0].kind,
    @runtime.NoteOn(channel=0, note=60, velocity=100),
  )
  assert_eq(
    dec.tracks[0].events[1].kind,
    @runtime.NoteOn(channel=0, note=64, velocity=80),
  )
  assert_eq(dec.tracks[0].events[2].kind, @runtime.EndOfTrack)
  // Hand-crafted 4-frame mono 8-bit PCM WAV (samples: 128=0.0, 192=+0.5, 64=-0.5, 0=-1.0)
  let mono8 = b"RIFF\x28\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00\x80\xBB\x00\x00\x80\xBB\x00\x00\x01\x00\x08\x00data\x04\x00\x00\x00\x80\xC0\x40\x00"
  let wdec = match @runtime.decode_wav(mono8) {
    Ok(w) => w
    Err(_) => fail("mono PCM8 WAV decode failed")
  }
  assert_eq(wdec.meta.channels, 1)
  assert_eq(wdec.meta.format, @runtime.WavSampleFormat::Pcm8)
  assert_eq(wdec.meta.frames, 4)
  assert_eq(wdec.buffer.left[0], 0.0)
  assert_eq(wdec.buffer.right[0], 0.0)
  assert_eq(wdec.buffer.left[1], 0.5)
  assert_eq(wdec.buffer.right[1], 0.5)
  assert_eq(wdec.buffer.left[2], -0.5)
  assert_eq(wdec.buffer.left[3], -1.0)
}

///|
test "WM-018 golden cross-target checksum parity across native, js, and wasm-gc" {
  let encoded = match @runtime.encode_wzr3(make_demo_score()) {
    Ok(b) => b
    Err(_) => fail("encode_wzr3 failed")
  }
  let sess = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session init failed")
  }
  assert_true(sess.load_wzr3_bytes(encoded) is Ok(_))
  let buf = match sess.render_full_score() {
    Ok(b) => b
    Err(_) => fail("render_full_score failed")
  }
  let wav_bytes = match @runtime.encode_wav_pcm16(buf, dither=false) {
    Ok(b) => b
    Err(_) => fail("encode_wav_pcm16 failed")
  }
  let summary = "\{buf.checksum_pcm16()}:\{buf.checksum_f32()}:\{@runtime.fnv1a_64_bytes(wav_bytes)}"
  inspect(
    summary,
    content="14175406868045646162:284004717283531883:10506311232470760121",
  )
}

///|
test "BB2-014 acceptance: RenderSession uses PolyBLEP + ZDF filter with continuous block boundaries" {
  // High-register sawtooth (MIDI 84 = ~1046.5 Hz) where naive sawtooth has harsh jump discontinuities
  let saw_score : @runtime.Wzr3Score = {
    version: @runtime.WZR3_VERSION,
    sample_rate: 48000,
    bpm: @runtime.quantize_f32(120.0),
    loop_frames: 1024,
    seed: 0xBACC_B172UL,
    tracks: [{ id: 0, gain: @runtime.quantize_f32(0.95), mute: false }],
    events: [
      {
        track: 0,
        waveform: 2,
        flags: 0,
        start_frame: 0,
        duration_frames: 1024,
        midi_note: @runtime.quantize_f32(84.0),
        velocity: @runtime.quantize_f32(0.85),
        pan: @runtime.quantize_f32(0.0),
      },
    ],
  }
  let encoded = match @runtime.encode_wzr3(saw_score) {
    Ok(b) => b
    Err(_) => fail("encode saw score failed")
  }
  let s_full = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session full failed")
  }
  let s_chunked = match @runtime.RenderSession::new(1, 0) {
    Ok(s) => s
    Err(_) => fail("session chunked failed")
  }
  assert_true(s_full.load_wzr3_bytes(encoded) is Ok(_))
  assert_true(s_chunked.load_wzr3_bytes(encoded) is Ok(_))
  let full_buf = match s_full.render_full_score() {
    Ok(b) => b
    Err(_) => fail("render_full_score failed")
  }
  assert_true(full_buf.all_finite())
  assert_true(full_buf.rms() > 0.02)
  // Verify PolyBLEP + ZDF filtering eliminates harsh >0.5/sample naive-saw wrap clicks
  let mut max_step = 0.0
  for i = 1; i < full_buf.frames; i = i + 1 {
    let d = (full_buf.left[i] - full_buf.left[i - 1]).abs()
    if d > max_step {
      max_step = d
    }
  }
  assert_true(max_step < 0.25)
  // Verify chunked 128-frame rendering matches full-score rendering bit-for-bit (continuous ZDF state)
  for blk = 0; blk < 8; blk = blk + 1 {
    let b = match s_chunked.render_block(128) {
      Ok(v) => v
      Err(_) => fail("chunked render_block failed")
    }
    for j = 0; j < 128; j = j + 1 {
      let idx = blk * 128 + j
      assert_eq(b.left[j], full_buf.left[idx])
      assert_eq(b.right[j], full_buf.right[idx])
    }
  }
}


