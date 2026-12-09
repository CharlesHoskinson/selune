# Jenevelle Wasm-GC wiring

A MoonBit program compiled to Wasm-GC draws, runs a frame loop, reads keyboard and pointer input and plays Web Audio through the generated ABI v3 imports, with no JavaScript-target application bundle.

## ADDED Requirements

### Requirement: JWG-001 Generated v3 import declarations

When the Jenevelle generator emits the ABI v3 bridge, the Jenevelle generator shall emit one MoonBit Wasm-GC import declaration for each operation in the v3 operation manifest.

#### Scenario: Acceptance

- **GIVEN** the pinned v3 operation manifest and its ABI digest
- **WHEN** the generator runs with the ABI v3 option on a clean tree
- **THEN** the generated declaration file holds one import from module selune.web.v3 per manifest operation, with the manifest name and Wasm signature

#### Scenario: Negative control

- **GIVEN** a generator mutant that skips every operation with an externref parameter
- **WHEN** the declaration file is compared with the manifest
- **THEN** the missing declarations fail the comparison

Evidence ceiling L1.

### Requirement: JWG-002 Declaration drift refusal

If a committed v3 import declaration file differs from a fresh generation, then the Jenevelle generator check shall reject the tree.

#### Scenario: Acceptance

- **GIVEN** a tree whose committed declaration file equals a fresh generation
- **WHEN** the generator check regenerates into a scratch path and compares bytes
- **THEN** the check accepts the tree

#### Scenario: Negative control

- **GIVEN** a committed declaration file with one signature edited by hand
- **WHEN** the generator check compares it with a fresh generation
- **THEN** the check rejects the tree and names the changed operation

Evidence ceiling L1.

### Requirement: JWG-003 Generated import ownership

The Jenevelle Wasm-GC packages shall declare selune.web.v3 imports only in generated declaration files.

#### Scenario: Acceptance

- **GIVEN** the Jenevelle package tree after regeneration
- **WHEN** a scan lists every Wasm import declaration that names module selune.web.v3
- **THEN** each one lies in a generated declaration file

#### Scenario: Negative control

- **GIVEN** a hand-written selune.web.v3 import added to a Wasm-GC package source file
- **WHEN** the scan runs
- **THEN** the scan reports the hand-written declaration

Evidence ceiling L1.

### Requirement: JWG-004 Explicit bootstrap attachment

When a Wasm-GC application calls the explicit browser bootstrap, the Jenevelle bridge shall attach the canvas, WebGL2 and Web Audio ports of that instance to its generated v3 imports.

#### Scenario: Acceptance

- **GIVEN** a Wasm-GC module instantiated with the v3 bridge and admitted by the ABI handshake
- **WHEN** the application calls the explicit browser bootstrap
- **THEN** the canvas, WebGL2 and Web Audio ports of that instance report a live bridge and route calls to their imports

#### Scenario: Negative control

- **GIVEN** a bootstrap mutant that leaves the WebGL2 port on its headless stub
- **WHEN** the application issues a clear call
- **THEN** the traced import log shows no WebGL2 call and the case fails

Evidence ceiling L0.

### Requirement: JWG-005 WebGL2 operation routing

While a Wasm-GC WebGL2 port is attached to a live bridge, the Jenevelle WebGL2 port shall issue each port call through its generated v3 import.

#### Scenario: Acceptance

- **GIVEN** an attached Wasm-GC WebGL2 port and a traced bridge
- **WHEN** the application creates a texture, binds it and draws one quad
- **THEN** the trace holds the matching gl imports in call order with the same arguments as the JS target trace

#### Scenario: Negative control

- **GIVEN** a port mutant that drops the draw call when the instance count is one
- **WHEN** the trace is compared with the JS target trace
- **THEN** the missing draw import fails the comparison

Evidence ceiling L0.

### Requirement: JWG-006 Arena texture upload

When a Wasm-GC application uploads texture bytes from a MoonBit buffer, the Jenevelle WebGL2 port shall pass the staging arena offset and length of those bytes to one texture upload import.

#### Scenario: Acceptance

- **GIVEN** a MoonBit byte buffer with a known pattern and an attached WebGL2 port
- **WHEN** the application uploads the buffer as a texture
- **THEN** one texture upload import receives an arena offset and length whose bytes equal the buffer

#### Scenario: Negative control

- **GIVEN** a port mutant that passes the buffer length minus one
- **WHEN** the uploaded bytes are compared with the buffer
- **THEN** the short upload fails the comparison

Evidence ceiling L0.

### Requirement: JWG-007 Single upload per presented frame

When a Wasm-GC application presents a CPU framebuffer, the Jenevelle WebGL2 port shall issue exactly one texture upload for that frame.

#### Scenario: Acceptance

- **GIVEN** a CPU framebuffer presented on each of a run of frames
- **WHEN** the import trace is grouped by frame
- **THEN** each frame holds exactly one texture upload import

#### Scenario: Negative control

- **GIVEN** a present mutant that uploads the framebuffer row by row
- **WHEN** the trace is grouped by frame
- **THEN** the frames with more than one upload fail the case

Evidence ceiling L0.

### Requirement: JWG-008 Canvas 2D operation admission

Where the canvas 2D capability is enabled, the Jenevelle generator shall admit the canvas 2D context and image data operations into the v3 operation manifest under a regenerated ABI digest.

#### Scenario: Acceptance

- **GIVEN** an allowlist that names the canvas 2D context and image data operations
- **WHEN** the generator emits the v3 artifacts
- **THEN** the manifest lists those operations, the digest differs from the pre-change digest, and the glue and declarations carry the new digest

#### Scenario: Negative control

- **GIVEN** a generation that adds the operations but keeps the old digest
- **WHEN** the bootstrap compares the module digest with the glue digest
- **THEN** the bootstrap refuses to start under SWB3-004

Evidence ceiling L1.

### Requirement: JWG-009 Canvas 2D pixel blit

When a Wasm-GC application submits an RGBA pixel rectangle to a canvas 2D context, the Jenevelle canvas port shall draw the staging arena bytes of that rectangle with one image data operation.

#### Scenario: Acceptance

- **GIVEN** a canvas 2D context opened through the admitted operations and an RGBA rectangle in a MoonBit buffer
- **WHEN** the application submits the rectangle
- **THEN** one image data import receives the arena offset, length, width and height of the rectangle

#### Scenario: Negative control

- **GIVEN** a port mutant that swaps the width and height arguments
- **WHEN** the drawn rectangle is compared with the submitted bytes
- **THEN** the transposed result fails the comparison

Evidence ceiling L0.

### Requirement: JWG-010 Frame loop scheduling

While a Wasm-GC frame loop is running, the Jenevelle canvas port shall schedule each next frame through the generated animation frame import.

#### Scenario: Acceptance

- **GIVEN** a running Wasm-GC frame loop on an attached canvas port
- **WHEN** the browser delivers a run of animation frames
- **THEN** each frame callback is followed by one animation frame request import before the callback returns

#### Scenario: Negative control

- **GIVEN** a loop mutant that schedules the next frame through a JavaScript timer
- **WHEN** the import trace is read
- **THEN** the frames without an animation frame request fail the case

Evidence ceiling L0.

### Requirement: JWG-011 Frame loop stop

When a Wasm-GC application stops its frame loop, the Jenevelle canvas port shall cancel the pending animation frame request.

#### Scenario: Acceptance

- **GIVEN** a running Wasm-GC frame loop with one pending request
- **WHEN** the application stops the loop
- **THEN** one animation frame cancel import receives the pending request id and no later frame callback runs

#### Scenario: Negative control

- **GIVEN** a stop mutant that clears the loop flag without cancelling
- **WHEN** the browser delivers the next frame
- **THEN** the late frame callback fails the case

Evidence ceiling L0.

### Requirement: JWG-012 Keyboard delivery

When the browser dispatches a key event to a listener registered through the Wasm-GC canvas port, the Jenevelle canvas port shall deliver the key code and press state to the MoonBit input handler.

#### Scenario: Acceptance

- **GIVEN** a key listener registered through the generated key listener import
- **WHEN** the harness dispatches a key down and a key up event for one key
- **THEN** the MoonBit input handler receives that key code as pressed, then as released

#### Scenario: Negative control

- **GIVEN** a dispatch mutant that drops key up events
- **WHEN** the handler state is read after the key up
- **THEN** the key still held fails the case

Evidence ceiling L0.

### Requirement: JWG-013 Pointer delivery

When the browser dispatches a pointer event to a listener registered through the Wasm-GC canvas port, the Jenevelle canvas port shall deliver the pointer position and button state to the MoonBit input handler.

#### Scenario: Acceptance

- **GIVEN** a pointer listener registered through the generated pointer listener import
- **WHEN** the harness dispatches a pointer down at a known canvas position
- **THEN** the MoonBit input handler receives that position and the pressed button

#### Scenario: Negative control

- **GIVEN** a dispatch mutant that reports page coordinates instead of canvas coordinates
- **WHEN** the harness dispatches the same event on an offset canvas
- **THEN** the position mismatch fails the case

Evidence ceiling L0.

### Requirement: JWG-014 Arena audio decode

When a Wasm-GC application decodes encoded audio bytes from a MoonBit buffer, the Jenevelle Web Audio port shall pass the staging arena offset and length of those bytes to the audio decode import.

#### Scenario: Acceptance

- **GIVEN** an encoded audio clip in a MoonBit buffer and an attached Web Audio port
- **WHEN** the application decodes the clip
- **THEN** one audio decode import receives the arena offset and length of the clip and its success callback returns a buffer handle

#### Scenario: Negative control

- **GIVEN** a port mutant that passes a zero length
- **WHEN** the decode settles
- **THEN** the error callback or missing buffer handle fails the case

Evidence ceiling L0.

### Requirement: JWG-015 Sample playback

When a Wasm-GC application plays a decoded sample, the Jenevelle Web Audio port shall start one buffer source through the generated v3 audio imports.

#### Scenario: Acceptance

- **GIVEN** a resumed audio context under SWB3-022 and a decoded buffer handle
- **WHEN** the application plays the sample
- **THEN** the trace holds one buffer source creation, one buffer assignment, one connection and one start import for that sample

#### Scenario: Negative control

- **GIVEN** a playback mutant that omits the connection to the destination
- **WHEN** the trace is read
- **THEN** the missing connection import fails the case

Evidence ceiling L0.

### Requirement: JWG-016 Wasm-GC only loader

When the generated Wasm-GC loader boots an application, the Jenevelle loader shall not import a JavaScript-target application bundle.

#### Scenario: Acceptance

- **GIVEN** the generated Wasm-GC loader and a page that serves no JavaScript-target application bundle
- **WHEN** the page boots in headless Chromium
- **THEN** the application runs and the network log holds no request for a JavaScript-target bundle

#### Scenario: Negative control

- **GIVEN** the current preview loader that imports the JavaScript-target bundle after boot
- **WHEN** the network log is read
- **THEN** the bundle request fails the case

Evidence ceiling L0.

### Requirement: JWG-017 Wasm-GC frame loop exit gate

When the release gate runs the interactive Wasm-GC frame loop fixture with a 320 by 200 indexed framebuffer in headless Chromium, the Jenevelle browser harness shall write a receipt bound to the tested Wasm module bytes.

#### Scenario: Acceptance

- **GIVEN** the frame loop fixture module, its loader and the v3 glue served with no JavaScript-target bundle
- **WHEN** the harness runs the fixture in headless Chromium, injects one key press and stops the loop
- **THEN** the receipt names the SHA-256 of the module, glue and loader, the tree, the frame count, one texture upload per frame, the frame that changed after the key press, and wasmGcFrameLoopAttested true

#### Scenario: Negative control

- **GIVEN** a receipt written from a run whose module bytes differ from the tested module
- **WHEN** the receipt is checked against the served bytes
- **THEN** the digest mismatch fails the gate

Evidence ceiling L0.

### Requirement: JWG-018 Fixture key response

When the frame loop fixture receives an injected key press, the Wasm-GC fixture application shall draw a framebuffer that differs from the framebuffer before the key press.

#### Scenario: Acceptance

- **GIVEN** the frame loop fixture running in headless Chromium
- **WHEN** the harness injects one key press
- **THEN** the uploaded framebuffer bytes of a later frame differ from those of the frame before the key press

#### Scenario: Negative control

- **GIVEN** a fixture mutant that ignores input
- **WHEN** the harness injects the same key press
- **THEN** the unchanged framebuffer fails the case

Evidence ceiling L0.

### Requirement: JWG-019 JavaScript fallback detection

If any frame of the Wasm-GC frame loop fixture runs in the JavaScript-target build, then the Jenevelle browser harness shall record the run as failed.

#### Scenario: Acceptance

- **GIVEN** a fixture run in which every frame callback is a Wasm-GC export
- **WHEN** the harness checks the source of each frame callback
- **THEN** the run is not marked failed for fallback

#### Scenario: Negative control

- **GIVEN** a page that loads the JavaScript-target build and runs the frame loop there
- **WHEN** the harness checks the source of each frame callback
- **THEN** the run is recorded as failed

Evidence ceiling L0.

Acceptance command from the reviewed repository root, for each id.

```sh
node scripts/verify-wasm-gc-wiring.mjs --requirement <ID>
```
