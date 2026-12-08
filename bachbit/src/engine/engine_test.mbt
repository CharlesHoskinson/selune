///|
/// End-to-end integration tests for `hoskinson/walzer_mbt/engine`:
/// exercises all 13 MoonBit packages together on real multi-track `.wzr`
/// compositions, live hot-swap boundary partitioning, intensity layers,
/// and automated spectral/true-peak/LUFS audio QA.

///|
const KANAL_MBT_WZR : String =
  #|tempo 116
  #|bars 2
  #|scale "C minor"
  #|tuning "12edo"
  #|master { ceiling: -1.0, drive: 0.3 }
  #|
  #|kick: s("bd ~ bd ~").gain(0.95).orbit(0)
  #|snare: s("~ sd ~ sd").gain(0.75).orbit(0)
  #|hats: s("hh*8").gain(0.35).cut(1).orbit(0)
  #|bass: note("c2 c2 g1 bb1").s("saw").ftype("ladder").lpf(520).resonance(1.4).duck(0.55).gain(0.85).orbit(1)
  #|chords: chord("Cm7 Abmaj7 Fm7 G7").s("supersaw").voicing().detune(0.55).lpf(2800).room(0.35).rt60(2.4).duck(0.45).gain(0.62).orbit(2)
  #|arp: note("c4 eb4 g4 bb4 c5 g4 eb4 d4").s("tzfm").fm(2.2).fmh(2.0).lpf(4200).delay(0.25).delayfb(0.35).gain(0.48).orbit(2)

///|
const DAHOAM_MBT_WZR : String =
  #|tempo 104
  #|bars 2
  #|scale "G major"
  #|tuning "5limit"
  #|master { ceiling: -1.0, drive: 0.15 }
  #|
  #|kick: s("bd ~ ~ bd").gain(0.8).orbit(0)
  #|marimba: note("g4 b4 d5 g5 e5 d5 b4 a4").s("marimba").room(0.3).rt60(1.8).gain(0.85).orbit(1)
  #|harp: note("g3 d4 g4 b4 d4 a4 d5 fs5").s("pluck").delay(0.22).delayfb(0.3).room(0.35).gain(0.72).orbit(2)
  #|chords: chord("G Em C D").s("triangle").voicing().lpf(2400).room(0.28).gain(0.55).orbit(2)
  #|bass: note("g2 e2 c2 d2").s("sine").gain(0.75).orbit(1)

///|
const SHOWCASE_V3_WZR : String =
  #|tempo 124
  #|bars 2
  #|scale "D minor"
  #|tuning "19edo"
  #|master { ceiling: -1.0, drive: 0.25 }
  #|
  #|kick: s("bd*4").gain(0.95).orbit(0)
  #|clap: s("~ cp ~ cp").gain(0.68).orbit(0)
  #|hats: s("hh*8").gain(0.32).cut(1).orbit(0)
  #|bass: note("d2 d2 a1 c2").s("tzfm").fm(2.5).fmh(1.5).ftype("ladder").lpf(680).resonance(1.2).duck(0.6).gain(0.88).orbit(1)
  #|lead: chord("Dm7 Bbmaj7 Gm7 A7").s("supersaw").voicing().detune(0.6).lpf(3600).room(0.38).rt60(2.6).duck(0.5).intensity(0.5, 1.0).gain(0.65).orbit(2)
  #|bells: note("d5 a4 f5 e5").s("bell").delay(0.25).delayfb(0.35).room(0.4).intensity(0.6, 1.0).gain(0.45).orbit(3)

///|
test "end-to-end kanal-mbt song renders clean WAV passing spectral and LUFS QA" {
  let res = @engine.render_wzr_song(
    KANAL_MBT_WZR,
    sample_rate=24000.0,
    loops=1,
    tail_sec=0.5,
    intensity=0.9,
  )
  assert_eq(res.qa.verdict, "passed")
  assert_eq(res.qa.non_finite_count, 0)
  assert_true(res.qa.true_peak_dbtp <= -0.5)
  assert_true(res.qa.max_dc_offset < 0.01)
  assert_true(res.wav_pcm16.length() > 44)
  assert_true(res.voices_triggered >= 20)
  assert_true(res.graph_buffers > 0)
  assert_true(res.loudness.integrated_lufs > -35.0)
}

///|
test "end-to-end dahoam-mbt 5-limit JI physical modeling song passes QA" {
  let res = @engine.render_wzr_song(
    DAHOAM_MBT_WZR,
    sample_rate=24000.0,
    loops=1,
    tail_sec=0.5,
    intensity=0.85,
  )
  assert_eq(res.qa.verdict, "passed")
  assert_eq(res.qa.non_finite_count, 0)
  assert_true(res.qa.true_peak_dbtp <= -0.5)
  assert_true(res.voices_triggered >= 16)
}

///|
test "end-to-end showcase-v3 19-EDO intensity gating and live hot-swap" {
  let low = @engine.render_wzr_song(
    SHOWCASE_V3_WZR,
    sample_rate=16000.0,
    loops=1,
    tail_sec=0.25,
    intensity=0.2,
  )
  let high = @engine.render_wzr_song(
    SHOWCASE_V3_WZR,
    sample_rate=16000.0,
    loops=1,
    tail_sec=0.25,
    intensity=0.95,
  )
  assert_eq(low.qa.verdict, "passed")
  assert_eq(high.qa.verdict, "passed")
  assert_true(high.voices_triggered > low.voices_triggered)

  let (g1, g2, ok) = @engine.verify_live_hotswap_transition(
    KANAL_MBT_WZR,
    SHOWCASE_V3_WZR,
    1.0,
  )
  assert_true(ok)
  assert_true(g1 > 0)
  assert_true(g2 > 0)
}
