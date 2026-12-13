# Learning-0007: Obstacle coasting needs cadence and distance checks

- **Date:** 2026-12-12
- **Version:** `v0.8.0`
- **Subsystem:** `apps/demo-place`

## Symptom

The parked probe reached 120 FPS in a session whose 120 FPS coast averaged
62.5 Hz. In another run, the 60 and 20 FPS traces ended before the 7 m exit.

## Cause

The parked probe measures a different workload from the coast. A five-second
window can also end before either lower-rate trace reaches the exit.

## Fix

Measure cadence during each coast, sample for eight seconds after the gate,
and require a forward exit crossing for the reference. Report the exit
comparison as inconclusive when a lower-rate trace lacks that crossing. The
synthetic verdict tests cover an unreached exit and an incomplete reference.
Section 5.4 of the [specification](../specs/wheel-contact-edge-force.md)
records the individual attempts.
