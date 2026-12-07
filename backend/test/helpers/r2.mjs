/** An in-memory stand-in for the R2 bucket binding. */

export function createR2() {
  const store = new Map();

  return {
    store,
    async put(key, value, options = {}) {
      const bytes =
        value instanceof Uint8Array
          ? value
          : new Uint8Array(value?.buffer ?? value, value?.byteOffset ?? 0, value?.byteLength ?? 0);
      store.set(key, { bytes, httpMetadata: options.httpMetadata ?? {} });
      return { key, size: bytes.byteLength };
    },
    async get(key) {
      const entry = store.get(key);
      if (!entry) return null;
      return {
        key,
        size: entry.bytes.byteLength,
        httpMetadata: entry.httpMetadata,
        async arrayBuffer() {
          return entry.bytes.buffer.slice(
            entry.bytes.byteOffset,
            entry.bytes.byteOffset + entry.bytes.byteLength,
          );
        },
      };
    },
    async head(key) {
      const entry = store.get(key);
      return entry ? { key, size: entry.bytes.byteLength } : null;
    },
    async delete(key) {
      store.delete(key);
    },
  };
}
