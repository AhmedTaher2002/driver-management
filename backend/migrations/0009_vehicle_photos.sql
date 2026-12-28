-- Vehicle photos. The account has no R2 bucket, so the bytes live here as
-- base64 with the row as the pointer. A photo is capped at 700 KB on upload.
CREATE TABLE vehicle_photos (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  vehicle_id TEXT NOT NULL REFERENCES vehicles(id),
  filename TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  byte_size INTEGER NOT NULL,
  data_b64 TEXT NOT NULL,
  uploaded_by TEXT REFERENCES accounts(id),
  created_at INTEGER NOT NULL
);
CREATE INDEX vehicle_photos_vehicle ON vehicle_photos(vehicle_id);
CREATE INDEX vehicle_photos_owner ON vehicle_photos(owner_id);
