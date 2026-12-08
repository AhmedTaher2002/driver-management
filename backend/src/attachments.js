/**
 * Photos. A phone records an expense offline with its picture, and the picture
 * waits in its outbox until there is a connection. Upload is a plain binary
 * body, so a phone can stream the file without building a multipart envelope:
 *
 *   POST /api/attachments?entityType=expense&entityId=<server id>&filename=..&mimeType=..
 *   body: the bytes
 *
 * and the download is scoped like everything else:
 *
 *   GET /api/attachments/<id>/content
 */

import { randomHex } from './auth.js';
import { optionalString } from './http.js';
import { ROLES, buildWhere, tenantScope } from './scope.js';

const MAX_BYTES = 10 * 1024 * 1024;
const ENTITY_TYPES = new Set(['expense', 'trip', 'maintenance', 'settlement']);

export class AttachmentError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

function safeName(name) {
  return name.replace(/[^\w.\-]+/g, '_').slice(0, 120) || 'photo';
}

/** The photo's row, or null when it is outside this account's scope. */
async function attachmentInScope(env, account, id) {
  const row = await env.DB.prepare('SELECT * FROM attachments WHERE id = ?').bind(id).first();
  if (!row) return null;
  if (account.role === ROLES.superAdmin) return row;
  if (!account.owner_id || row.owner_id !== account.owner_id) return null;
  if (account.role === ROLES.ownerAdmin) return row;

  // A driver only sees the photos of his own trips and expenses.
  const table = row.entity_type === 'trip' ? 'trips' : 'expenses';
  if (row.entity_type !== 'trip' && row.entity_type !== 'expense') return null;
  const where = buildWhere(tenantScope(account, table), [
    { sql: 'id = ?', params: [row.entity_id] },
  ]);
  const entity = await env.DB.prepare(`SELECT id FROM ${table} WHERE ${where.sql}`)
    .bind(...where.params)
    .first();
  return entity ? row : null;
}

export async function uploadAttachment(env, account, request) {
  if (!env.BUCKET) {
    // No bucket on this deployment: the phone keeps the full-size photo and sends
    // a thumbnail inside the expense row instead.
    throw new AttachmentError('Photo storage is not configured on this deployment.', 503);
  }
  const url = new URL(request.url);
  const entityType = optionalString(url.searchParams.get('entityType'), 20) ?? 'expense';
  if (!ENTITY_TYPES.has(entityType)) {
    throw new AttachmentError('entityType must be expense, trip, maintenance or settlement.');
  }
  const entityId = optionalString(url.searchParams.get('entityId'), 60);
  if (!entityId) throw new AttachmentError('entityId is required.');

  const table = entityType === 'trip' ? 'trips' : entityType === 'expense' ? 'expenses' : null;
  if (!table) throw new AttachmentError('Photos are only accepted for trips and expenses so far.');
  const where = buildWhere(tenantScope(account, table), [
    { sql: 'id = ?', params: [entityId] },
  ]);
  const entity = await env.DB.prepare(`SELECT id, owner_id FROM ${table} WHERE ${where.sql}`)
    .bind(...where.params)
    .first();
  if (!entity) throw new AttachmentError('That row is not on this account.', 404);

  const bytes = new Uint8Array(await request.arrayBuffer());
  if (!bytes.byteLength) throw new AttachmentError('The photo is empty.');
  if (bytes.byteLength > MAX_BYTES) throw new AttachmentError('The photo is larger than 10 MB.', 413);

  const mimeType =
    optionalString(url.searchParams.get('mimeType'), 100) ??
    optionalString(request.headers.get('content-type'), 100) ??
    'application/octet-stream';
  const filename = safeName(optionalString(url.searchParams.get('filename'), 200) ?? 'photo.jpg');

  if (!env.BUCKET) throw new AttachmentError('Photo storage is not configured.', 503);

  const id = `att_${randomHex(10)}`;
  const key = `${entity.owner_id}/${entityType}/${entityId}/${id}-${filename}`;
  await env.BUCKET.put(key, bytes, { httpMetadata: { contentType: mimeType } });

  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO attachments (id, owner_id, entity_type, entity_id, r2_key, filename,
                              mime_type, byte_size, uploaded_by, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
  )
    .bind(id, entity.owner_id, entityType, entityId, key, filename, mimeType, bytes.byteLength, account.id, now)
    .run();

  return {
    attachment: {
      id,
      entityType,
      entityId,
      filename,
      mimeType,
      byteSize: bytes.byteLength,
      url: `/api/attachments/${id}/content`,
      createdAt: now,
    },
  };
}

export async function downloadAttachment(env, account, id) {
  const row = await attachmentInScope(env, account, id);
  if (!row) throw new AttachmentError('No such photo.', 404);
  if (!env.BUCKET) throw new AttachmentError('Photo storage is not configured.', 503);

  const object = await env.BUCKET.get(row.r2_key);
  if (!object) throw new AttachmentError('No such photo.', 404);

  return new Response(object.body ?? (await object.arrayBuffer()), {
    status: 200,
    headers: {
      'content-type': row.mime_type,
      'content-length': String(row.byte_size),
      'cache-control': 'private, max-age=86400',
    },
  });
}

/** `id → photo rows` for a set of rows of one entity type. */
export async function photosFor(env, entityType, ids) {
  const wanted = [...new Set(ids.filter(Boolean))];
  const byEntity = new Map();
  if (!wanted.length) return byEntity;

  const placeholders = wanted.map(() => '?').join(', ');
  const { results } = await env.DB.prepare(
    `SELECT * FROM attachments
      WHERE entity_type = ? AND entity_id IN (${placeholders})
      ORDER BY created_at`,
  )
    .bind(entityType, ...wanted)
    .all();

  for (const row of results) {
    const list = byEntity.get(row.entity_id) ?? [];
    list.push({
      id: row.id,
      filename: row.filename,
      mimeType: row.mime_type,
      byteSize: row.byte_size,
      url: `/api/attachments/${row.id}/content`,
      createdAt: row.created_at,
    });
    byEntity.set(row.entity_id, list);
  }
  return byEntity;
}
