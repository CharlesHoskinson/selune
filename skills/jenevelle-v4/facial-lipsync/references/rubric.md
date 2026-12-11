# Facial Performance and Lip-Sync Alignment Technical Rubric

**Skill:** `facial-lipsync` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Audits speech synchronization on the rational clip clock so browser WebAudio playback and morph-target weights stay locked.

## Evaluation Formulas

1. Offset in ms = |viseme_frame - phoneme_frame| * (sample_rate.den / sample_rate.num) * 1000.
2. Coverage = valid paired cues with non-empty viseme and 0 <= weight <= 1 divided by total cues.

## Failure Interpretation and Escalation

- When `CRIT-FACE-01` fails, shift the flagged viseme keyframe within +/- 1 frame of its paired phoneme onset.
- When `CRIT-FACE-02` fails, clamp morph weights to [0, 1] and bind missing viseme keys.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
