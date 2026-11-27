import assert from 'node:assert/strict';
import test from 'node:test';
import {
  bucketId,
  newPairIpKeys,
  windowSlot,
} from './device_pairing_bucket_filter.mjs';

const at = (slot, minutes = 0) =>
  new Date(slot * 900_000 + minutes * 60_000).toISOString();
const pairIp = (slot, key, count) => ({
  kind: 'pair_ip', key, window_seconds: 900, window_start: at(slot), count,
});

test('hanya kunci pair_ip baru di jendela yang diminta yang dihitung', () => {
  const target = 100;
  const rows = [
    pairIp(target - 2, 'aaa', 5), // jendela e/f/h
    pairIp(target - 1, 'bbb', 5), // jendela g
    pairIp(target, 'ccc', 3), // jendela kasus i
  ];
  assert.deepEqual(newPairIpKeys(rows, new Map(), target).map((r) => r.key), ['ccc']);
  assert.equal(windowSlot(pairIp(target, 'ccc', 3).window_start), target);
});

test('beberapa kunci palsu di jendela yang sama tetap terlihat', () => {
  const target = 100;
  const rows = [pairIp(target, 'ccc', 1), pairIp(target, 'ddd', 1), pairIp(target, 'eee', 1)];
  assert.equal(newPairIpKeys(rows, new Map(), target).length, 3);
});

test('kunci yang sudah ada di baseline tidak ikut dihitung', () => {
  const target = 100;
  const old = pairIp(target, 'ccc', 2);
  const rows = [old, pairIp(target, 'ddd', 3)];
  const baseline = new Map([[bucketId(old), 2]]);
  assert.deepEqual(newPairIpKeys(rows, baseline, target).map((r) => r.key), ['ddd']);
});

test('kind lain di jendela yang sama diabaikan', () => {
  const target = 100;
  const rows = [
    { kind: 'pair_global', key: 'global', window_seconds: 900, window_start: at(target), count: 3 },
    pairIp(target, 'ccc', 3),
  ];
  assert.deepEqual(newPairIpKeys(rows, new Map(), target).map((r) => r.kind), ['pair_ip']);
});
