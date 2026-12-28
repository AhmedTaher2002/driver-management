/**
 * Vehicle photos. The account has no R2 bucket, so the bytes live in D1 as
 * base64 and the row is the pointer: a photo is small on purpose (700 KB cap),
 * and it is read back through the same tenant scope as the car it belongs to.
 *
 * Only the owner admin uploads or assigns a driver; the driver of that car can
 * look at its photos, and nobody outside the tenant can see either.
 */

import { randomHex } from './auth.js';
import { fail, json, optionalString } from './http.js';
import { ROLES } from './scope.js';

const MAX_BYTES = 700 * 1024;
const TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);

function toBase64(bytes) {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 32768) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 32768));
  }
  return btoa(binary);
}

function fromBase64(text) {
  const binary = atob(text);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

/** The car, if this account may see it at all. */
async function visibleVehicle(env, account, vehicleId) {
  if (account.role === ROLES.superAdmin || !account.owner_id) return null;
  const row = await env.DB.prepare(
    'SELECT id, owner_id, driver_id FROM vehicles WHERE id = ? AND owner_id = ?',
  )
    .bind(vehicleId, account.owner_id)
    .first();
  if (!row) return null;
  if (account.role === ROLES.ownerAdmin) return row;
  if (account.role === ROLES.driver && account.driver_id && row.driver_id === account.driver_id) {
    return row;
  }
  return null;
}

const missing = () => fail(404, 'not_found', 'No such photo.');

export async function uploadVehiclePhoto(env, account, request, vehicleId) {
  if (account.role !== ROLES.ownerAdmin) return missing();
  const vehicle = await visibleVehicle(env, account, vehicleId);
  if (!vehicle) return missing();

  const mimeType = (optionalString(request.headers.get('content-type'), 100) ?? '')
    .split(';')[0]
    .trim();
  if (!TYPES.has(mimeType)) {
    return fail(400, 'bad_type', 'The photo must be a JPEG, PNG or WebP image.');
  }
  const bytes = new Uint8Array(await request.arrayBuffer());
  if (!bytes.byteLength) return fail(400, 'empty', 'The photo is empty.');
  if (bytes.byteLength > MAX_BYTES) return fail(413, 'too_large', 'The photo is larger than 700 KB.');

  const url = new URL(request.url);
  const filename = (optionalString(url.searchParams.get('filename'), 200) ?? 'photo')
    .replace(/[^\w.\-]+/g, '_')
    .slice(0, 120);
  const id = `vph_${randomHex(12)}`;
  const now = Date.now();

  await env.DB.prepare(
    `INSERT INTO vehicle_photos
       (id, owner_id, vehicle_id, filename, mime_type, byte_size, data_b64, uploaded_by, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
  )
    .bind(
      id,
      vehicle.owner_id,
      vehicle.id,
      filename,
      mimeType,
      bytes.byteLength,
      toBase64(bytes),
      account.id,
      now,
    )
    .run();

  return json(
    {
      photo: {
        id,
        vehicleId: vehicle.id,
        filename,
        mimeType,
        byteSize: bytes.byteLength,
        url: `/api/vehicle-photos/${id}/content`,
        createdAt: now,
      },
    },
    201,
  );
}

export async function listVehiclePhotos(env, account, vehicleId) {
  const vehicle = await visibleVehicle(env, account, vehicleId);
  if (!vehicle) return missing();
  const { results } = await env.DB.prepare(
    `SELECT id, filename, mime_type, byte_size, created_at FROM vehicle_photos
      WHERE vehicle_id = ? AND owner_id = ? ORDER BY created_at`,
  )
    .bind(vehicle.id, vehicle.owner_id)
    .all();
  return json({
    photos: results.map((row) => ({
      id: row.id,
      vehicleId: vehicle.id,
      filename: row.filename,
      mimeType: row.mime_type,
      byteSize: row.byte_size,
      url: `/api/vehicle-photos/${row.id}/content`,
      createdAt: row.created_at,
    })),
  });
}

export async function downloadVehiclePhoto(env, account, photoId) {
  const row = await env.DB.prepare('SELECT * FROM vehicle_photos WHERE id = ?').bind(photoId).first();
  if (!row) return missing();
  const vehicle = await visibleVehicle(env, account, row.vehicle_id);
  if (!vehicle || vehicle.owner_id !== row.owner_id) return missing();
  return new Response(fromBase64(row.data_b64), {
    status: 200,
    headers: {
      'content-type': row.mime_type,
      'content-length': String(row.byte_size),
      'cache-control': 'private, no-store',
    },
  });
}

/**
 * PATCH /api/vehicles/:id — the one field the owner changes after the car
 * exists: which driver has it. A driver from another owner is refused, and
 * `driverId: null` takes the car back.
 */
export async function assignVehicleDriver(env, account, request, vehicleId) {
  if (account.role !== ROLES.ownerAdmin) {
    return fail(403, 'forbidden', 'Only the owner admin can assign a driver.');
  }
  const vehicle = await visibleVehicle(env, account, vehicleId);
  if (!vehicle) return fail(404, 'not_found', 'No such car.');

  let body = null;
  try {
    body = await request.json();
  } catch {
    body = null;
  }
  const driverId = optionalString(body?.driverId, 60);
  if (driverId) {
    const driver = await env.DB.prepare('SELECT id FROM drivers WHERE id = ? AND owner_id = ?')
      .bind(driverId, vehicle.owner_id)
      .first();
    if (!driver) return fail(400, 'bad_driver', 'That driver does not belong to this owner.');
  }

  await env.DB.prepare(
    'UPDATE vehicles SET driver_id = ?, updated_at = ?, version = version + 1 WHERE id = ? AND owner_id = ?',
  )
    .bind(driverId ?? null, Date.now(), vehicle.id, vehicle.owner_id)
    .run();

  return json({ vehicle: { id: vehicle.id, driverId: driverId ?? null } });
}
