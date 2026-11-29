///|
/// Whitebox verification tests run via `moon test --target js --deny-warn`.

///|
test "js syntax and wasm-gc artifact" {
  let r = verify_syntax_and_wasm(game_dir())
  if !r.ok {
    fail(r.summary + " :: " + r.detail)
  }
}

///|
test "elevenlabs 23-cue manifest and mastered mp3 files" {
  let r = verify_audio_manifest(game_dir())
  if !r.ok {
    fail(r.summary)
  }
}

///|
test "atlas 256x256 8x8 32-block 4-crack and node esm engine" {
  let r = verify_atlas_and_node_esm(game_dir())
  if !r.ok {
    fail(r.summary + " :: " + r.detail)
  }
}

///|
test "play.sh syntax and help contract" {
  let r = verify_play_sh(game_dir())
  if !r.ok {
    fail(r.summary + " :: " + r.detail)
  }
}

///|
test "headless chromium webgl2 launcher, game, and 23-cue spatial audio mixer" {
  let r = verify_http_and_chromium(game_dir())
  if !r.ok {
    fail(r.summary + " :: " + r.detail)
  }
}
