///|
#borrow(path_utf8, data)
extern "C" fn walzer_write_bytes(path_utf8 : Bytes, data : Bytes) -> Int32 = "walzer_write_bytes"

///|
#borrow(path_utf8)
extern "C" fn walzer_read_bytes(path_utf8 : Bytes) -> Bytes = "walzer_read_bytes"

///|
fn render_file_v2(
  name : String,
  in_path : String,
  out_path : String,
  tail_sec : Double,
  seed : UInt64,
  profile : @qa.MusicalityProfile,
) -> Unit {
  let raw = walzer_read_bytes(@utf8.encode(in_path))
  if raw.length() == 0 {
    println("ERROR reading " + in_path)
    abort("read failed")
  }
  let src = @utf8.decode(raw) catch {
    e => {
      println("ERROR decoding UTF-8 " + in_path + ": " + Debug::to_repr(e).to_string())
      abort("utf8 decode failed")
    }
  }
  let res = @engine.render_wzr_song_v2(
    src,
    sample_rate=48000.0,
    tail_sec~,
    seed~,
    profile~,
  ) catch {
    e => {
      println("ERROR rendering " + name + ": " + Debug::to_repr(e).to_string())
      abort("render failed")
    }
  }
  let rc = walzer_write_bytes(@utf8.encode(out_path), res.wav_pcm16)
  if rc != 0 {
    println("ERROR writing " + out_path + " rc=" + rc.to_string())
    abort("write failed")
  }
  let dur_sec = res.buffer.frames.to_double() / 48000.0
  let m = res.musicality
  let a = m.acoustic_evo
  let s = m.ssm_form
  let idy = m.idyom_lz
  let tg = m.tonal_groove
  println(
    "SONG=" +
    name +
    " qa_v1=" +
    res.qa.verdict +
    " mus_v2=" +
    m.verdict +
    " score=" +
    m.score.to_string() +
    " dur_s=" +
    dur_sec.to_string() +
    " voices=" +
    res.voices_triggered.to_string() +
    " poly=" +
    res.poly_peak.to_string() +
    " lufs=" +
    res.loudness.integrated_lufs.to_string() +
    " tp=" +
    res.qa.true_peak_dbtp.to_string() +
    " lra=" +
    a.lra_lu.to_string() +
    " cov=" +
    a.centroid_bar_cov.to_string() +
    " sil=" +
    a.negative_space_ratio.to_string() +
    " outro_drop=" +
    a.outro_drop_db.to_string() +
    " ic=" +
    idy.mean_ic_bits.to_string() +
    " ic_std=" +
    idy.ic_std_bits.to_string() +
    " lz=" +
    idy.lz76_norm.to_string() +
    " max_lag=" +
    s.max_lag_1_2_4.to_string() +
    " peaks=" +
    s.foote_section_peaks.to_string() +
    " t_rng=" +
    tg.tensile_strain_range.to_string() +
    " vel_std=" +
    tg.velocity_std.to_string() +
    " sub_wet=" +
    res.subdry_wet_energy.to_string() +
    " defects=" +
    m.defects.join("|"),
  )
}

///|
fn main {
  render_file_v2(
    "bachbit-fugue-dminor",
    "examples/bachbit-fugue-dminor.wzr",
    "artifacts/bachbit-fugue-dminor.wav",
    4.0,
    0xBACC_0001UL,
    @qa.MusicalityProfile::ClassicalContrapuntal,
  )
  render_file_v2(
    "kulitta-cathedral-nocturne",
    "examples/kulitta-cathedral-nocturne.wzr",
    "artifacts/kulitta-cathedral-nocturne.wav",
    4.5,
    0xBACC_0002UL,
    @qa.MusicalityProfile::ClassicalContrapuntal,
  )
  render_file_v2(
    "velvet-fractals-19edo",
    "examples/velvet-fractals-19edo.wzr",
    "artifacts/velvet-fractals-19edo.wav",
    3.5,
    0xBACC_0003UL,
    @qa.MusicalityProfile::ElectronicGroove,
  )
  render_file_v2(
    "midnight-velvet-swing",
    "examples/midnight-velvet-swing.wzr",
    "artifacts/midnight-velvet-swing.wav",
    3.5,
    0xBACC_0004UL,
    @qa.MusicalityProfile::ElectronicGroove,
  )
  render_file_v2(
    "alpine-eno-chamber",
    "examples/alpine-eno-chamber.wzr",
    "artifacts/alpine-eno-chamber.wav",
    4.0,
    0xBACC_0005UL,
    @qa.MusicalityProfile::AmbientEvolving,
  )
}
