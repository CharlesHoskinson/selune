# Physical Modeling Granular and Drums

## ADDED Requirements

### Requirement: WM-009 Waveguide Stability and Modal Pole Bounds

While the waveguide synthesizer or modal resonator bank processes audio frames, the physical modeling engine shall constrain every feedback damping gain and modal pole radius strictly below 1.0.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Karplus-Strong plucked strings across MIDI 28..96 and multi-mode struck bar resonators
- **WHEN** the physical modeling engine processes 48000 frames following impulse excitation
- **THEN** all output samples remain finite and tail energy decays strictly toward zero without divergence

#### Scenario: Negative control

- **GIVEN** a misconfigured resonator receives pole radius >= 1.0 or damping gain > 1.0
- **WHEN** the physical modeling parameter sanitizer validates mode poles and loop gains
- **THEN** the sanitizer clamps poles strictly below 1.0 and prevents exponential blowup

### Requirement: WM-010 Preallocated Granular Pool and Procedural Drums

While the granular synthesizer and procedural drum synthesizer render audio blocks, the procedural synthesis engine shall operate within pre-allocated fixed grain and resonator buffers without emitting non-finite samples.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** active granular cloud voices, WSOLA time-stretch frames, and retriggered 808/909 drum voices
- **WHEN** the procedural synthesis engine renders consecutive 128-frame stereo blocks including rapid retriggers
- **THEN** grain count never exceeds pool capacity, retriggered drums preserve continuous resonator energy without clicks, and all samples remain finite

#### Scenario: Negative control

- **GIVEN** a burst of 64 simultaneous grain triggers exceeds the 32-slot grain pool
- **WHEN** the granular scheduler allocates slots for the burst
- **THEN** the scheduler caps active grains at pool capacity without panicking or overflowing arrays

