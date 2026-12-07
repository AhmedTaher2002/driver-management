# Privacy

- Operational data (trips, expenses, balances, GPS history, attachments) is
  stored only on the user's devices. It is not uploaded to any server.
- The signaling service sees connection metadata only; an optional TURN relay
  sees encrypted traffic.
- eTrack receives only the API calls needed to read tracking data for the
  registered devices on the business account.
- Drivers can see which vehicle they are assigned to and what location data the
  business holds about them. Tracking is disclosed, never covert.
- Backups are created only when the administrator asks for one; nothing is
  uploaded automatically.
- Uninstalling the app destroys local data unless a backup was taken; this is
  stated in BACKUP_AND_RECOVERY.md.
