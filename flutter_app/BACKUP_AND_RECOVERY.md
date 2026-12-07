# Backup and recovery

- A backup is a zip of the database, the attachments folder and a manifest
  (schema version, creation time, per-file SHA-256), sealed with AES-256-GCM
  under a key derived from a user passphrase with PBKDF2-HMAC-SHA256.
- Restore verifies every hash before writing and refuses a mismatched schema
  version.
- Destinations: a folder the user picks. No automatic upload.
- The database key is included in the manifest so a restore can reopen the
  database; therefore the backup file plus the passphrase are both required.
- The admin sees a warning when the last backup is older than the configured
  threshold.

## Status
`BackupService` is implemented (create, seal, open, verify). The UI currently
collects a passphrase and reports readiness; choosing an output folder and
running the export end-to-end is the next task.
