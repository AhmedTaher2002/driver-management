# Automatic trip detection

`TripDetectionEngine` is pure Dart: same samples in, same events out. State is
persisted per IMEI in `trip_detection_states`.

## Signals
GPS speed, consecutive samples, displacement from the first candidate point,
ACC status, sample timestamps, and gap detection. ACC on alone never starts a
trip; a single sample never starts a trip.

## Settings (admin editable)
minimum speed (8 km/h), minimum consecutive samples (3), minimum movement
duration (90 s), minimum displacement (300 m), maximum GPS gap (10 min), stop
duration (5 min), trip completion timeout (15 min), ACC mandatory (off), maximum
segment distance for distance accumulation (5 km), minimum stop worth recording
(60 s).

## State machine
`idle -> movementCandidate -> inProgress -> stopCandidate -> completed`, with
`temporarilyStopped` used when a stop is recorded and movement resumes.
Terminal detection states stop the engine until reset.

## Guarantees
- One trip per real movement: the trip id is derived deterministically from the
  IMEI and the start minute, and the persisted state is restored on restart.
- A temporary stop does not end the trip; a stop longer than the configured
  duration does.
- A GPS gap longer than the completion timeout ends the trip at the last known
  movement time and flags uncertainty.
- Out-of-order or duplicate samples are ignored.
- Financial approval is never automatic: a detected trip ends in
  `pendingReview`.
