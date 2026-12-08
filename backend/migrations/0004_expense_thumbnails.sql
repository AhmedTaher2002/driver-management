-- A receipt thumbnail that travels inside the expense row.
--
-- Photos normally live in R2 and the row carries a pointer to them. Until the
-- bucket exists (and on a deployment that never has one), the driver's phone
-- shrinks the picture to a small JPEG at save time and sends it with the expense,
-- so the owner still sees the receipt. The full-size file stays on the phone.

ALTER TABLE expenses ADD COLUMN thumbnail_b64 TEXT;
