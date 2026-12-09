# Web services

Network, storage, clipboard, randomness, PCM audio, gamepad, cursor image and download ops, as the ABI v4 candidate of the Jenevelle bridge (council ruling Q3). The ABI v3 operation manifest and its digest are not changed. Op arguments and returns are in design.md; Web API sources are cited by URL and not pinned.

## ADDED Requirements

### Requirement: HBR-020 Network fetch

When a Wasm-GC module calls a fetch op of the ABI v4 candidate (start, read, abort, release), the Jenevelle bridge glue shall make the matching fetch, Response or AbortController call and report the HTTP status, body length and body bytes of a settled request through the callback and the staging arena.

Ops: `fetch_start_arena`, `fetch_read_into_arena`, `fetch_abort`, `fetch_release`.

Needed by: HAS-046..HAS-047, HAS-052, HTD-102, HTD-111.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/fetch, https://developer.mozilla.org/en-US/docs/Web/API/Response/arrayBuffer, https://developer.mozilla.org/en-US/docs/Web/API/AbortController/abort, https://developer.mozilla.org/en-US/docs/Web/API/Response.

#### Scenario: Acceptance

- **GIVEN** a local server that returns 200 and a 1000-byte body
- **WHEN** the module fetches the URL and reads the body in two 500-byte calls
- **THEN** the callback reports 200 and 1000 and the arena holds the body bytes in order

#### Scenario: Negative control

- **GIVEN** a request aborted with fetch_abort before it settles
- **WHEN** the harness waits for the callback
- **THEN** the callback reports the abort status and no body bytes are copied

Evidence ceiling L0.

### Requirement: HBR-021 Local storage

When a Wasm-GC module calls a local storage op of the ABI v4 candidate (getItem, setItem, removeItem), the Jenevelle bridge glue shall make that window.localStorage call with the UTF-8 key and value in the staging arena and write any returned value into the staging arena.

Ops: `local_storage_get_arena`, `local_storage_set_arena`, `local_storage_remove_arena`.

Needed by: HRF-204, HRF-218..HRF-219.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/localStorage, https://developer.mozilla.org/en-US/docs/Web/API/Storage/setItem, https://developer.mozilla.org/en-US/docs/Web/API/Storage/removeItem.

#### Scenario: Acceptance

- **GIVEN** a localStorage entry with key bevy_settings and a known RON value
- **WHEN** the module calls local_storage_get_arena with that key
- **THEN** the arena holds the value bytes

#### Scenario: Negative control

- **GIVEN** an empty localStorage
- **WHEN** the module calls local_storage_get_arena with the same key
- **THEN** the op returns -1 and writes nothing

Evidence ceiling L0.

### Requirement: HBR-022 Clipboard text

When a Wasm-GC module calls a clipboard op of the ABI v4 candidate (writeText, readText start, readText poll), the Jenevelle bridge glue shall make the matching navigator.clipboard call and pass the UTF-8 text between the staging arena and the clipboard.

Ops: `clipboard_write_text_arena`, `clipboard_read_text_start`, `clipboard_read_text_poll_arena`.

Needed by: HAS-142, HUI-083, HUI-312.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/writeText, https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/readText.

#### Scenario: Acceptance

- **GIVEN** a page with clipboard permission and the system clipboard holding the text paste me
- **WHEN** the module starts a read and polls until it settles
- **THEN** the arena holds paste me

#### Scenario: Negative control

- **GIVEN** a page where readText rejects for lack of permission
- **WHEN** the module starts a read and polls
- **THEN** the poll returns -2 and writes nothing

Evidence ceiling L0.

### Requirement: HBR-023 Crypto random bytes

When a Wasm-GC module calls crypto_get_random_values_arena for an arena range of at most 65536 bytes, the Jenevelle bridge glue shall fill that range with bytes from crypto.getRandomValues.

Ops: `crypto_get_random_values_arena`.

Needed by: HRF-129, HRF-144.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Crypto/getRandomValues.

#### Scenario: Acceptance

- **GIVEN** an arena range of 16 zero bytes
- **WHEN** the module calls crypto_get_random_values_arena twice on that range
- **THEN** the two results differ and neither is all zero

#### Scenario: Negative control

- **GIVEN** a range of 65537 bytes, above the getRandomValues limit
- **WHEN** the op runs
- **THEN** it returns -1 and the range is unchanged

Evidence ceiling L0.

### Requirement: HBR-024 PCM audio playback

When a Wasm-GC module calls audio_buffer_from_pcm_arena with planar 32-bit float samples, a channel count, a frame count and a sample rate, the Jenevelle bridge glue shall return an AudioBuffer handle whose channels hold exactly those samples.

Ops: `audio_buffer_from_pcm_arena`.

Needed by: HAS-148, HAS-152, HAS-156..HAS-157.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/BaseAudioContext/createBuffer.

#### Scenario: Acceptance

- **GIVEN** an OfflineAudioContext and 2 channels of 480 frames of a known sine at 48000 Hz in the arena
- **WHEN** the module builds the buffer and plays it through the v3 buffer source ops
- **THEN** the rendered output equals the samples

#### Scenario: Negative control

- **GIVEN** a glue mutant that reads the samples as interleaved
- **WHEN** the same buffer is rendered
- **THEN** the second channel differs and the case fails

Evidence ceiling L0.

### Requirement: HBR-025 Gamepad polling

When a Wasm-GC module calls a gamepad op of the ABI v4 candidate (getGamepads poll, connection listener), the Jenevelle bridge glue shall write the index, connected flag, id, button values and axis values of each gamepad into the staging arena or deliver each connection change to the registered callback.

Ops: `gamepad_poll_arena`, `gamepad_add_connection_listener`.

Needed by: HFD-148, HFD-155.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Navigator/getGamepads, https://developer.mozilla.org/en-US/docs/Web/API/Window/gamepadconnected_event.

#### Scenario: Acceptance

- **GIVEN** a harness gamepad with 17 buttons and 4 axes and button 0 pressed
- **WHEN** the module polls
- **THEN** the arena record holds index 0, connected 1, 17 buttons with button 0 at 1.0 and 4 axes

#### Scenario: Negative control

- **GIVEN** a glue mutant that skips the axes
- **WHEN** the same gamepad is polled
- **THEN** the axis count is 0 and the case fails

Evidence ceiling L0.

### Requirement: HBR-026 Cursor image

When a Wasm-GC module calls canvas_set_cursor_arena with a CSS cursor keyword or a PNG data URL with a hotspot, the Jenevelle bridge glue shall set the cursor style of that canvas to that value.

Ops: `canvas_set_cursor_arena`.

Needed by: HRN-171, HRN-183, HUI-344, HUI-354, HUI-357..HUI-360, HUI-365, HUI-367, HUI-432.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/CSS/cursor.

#### Scenario: Acceptance

- **GIVEN** a 16 by 16 RGBA cursor encoded to PNG by the MoonBit encoder and wrapped as a data URL with hotspot 8 8 and fallback default
- **WHEN** the module calls canvas_set_cursor_arena
- **THEN** the computed cursor style of the canvas is that URL with hotspot 8 8

#### Scenario: Negative control

- **GIVEN** a glue mutant that sets the style on document.body
- **WHEN** the same call runs
- **THEN** the canvas cursor style is unchanged and the case fails

Evidence ceiling L0.

### Requirement: HBR-027 Download blob

When a Wasm-GC module calls host_download_arena with a file name, a MIME type and bytes in the staging arena, the Jenevelle bridge glue shall start a browser download of a Blob holding those bytes under that file name.

Ops: `host_download_arena`.

Needed by: HRN-130, HXT-117, HXT-125.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/URL/createObjectURL_static.

#### Scenario: Acceptance

- **GIVEN** a PNG screenshot of 1234 bytes encoded by the MoonBit encoder
- **WHEN** the module calls host_download_arena with screenshot-0.png and image/png
- **THEN** the harness download has that name and those 1234 bytes

#### Scenario: Negative control

- **GIVEN** a glue mutant that truncates the blob to the first 1024 bytes
- **WHEN** the same download runs
- **THEN** the downloaded bytes differ and the case fails

Evidence ceiling L0.
