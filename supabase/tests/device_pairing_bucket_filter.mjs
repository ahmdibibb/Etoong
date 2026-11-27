/** Penyaring bucket kode pasang; dipisah agar dapat diuji tanpa akses hosted. */
export const windowSeconds = 900;

export const bucketId = ({ kind, key, window_seconds, window_start }) =>
  `${kind}/${key}/${window_seconds}/${window_start}`;

/** Slot jendela tetap 15 menit dari nilai window_start hosted. */
export const windowSlot = (windowStart) =>
  Math.floor(Date.parse(windowStart) / (windowSeconds * 1000));

/** Kunci `pair_ip` baru di jendela `slot` saja; jendela lama tidak ikut. */
export function newPairIpKeys(rows, baselineKeys, slot) {
  return rows.filter((row) =>
    row.kind === 'pair_ip' &&
    !baselineKeys.has(bucketId(row)) &&
    windowSlot(row.window_start) === slot
  );
}
