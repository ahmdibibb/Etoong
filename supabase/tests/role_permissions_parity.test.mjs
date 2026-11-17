// Paritas matriks izin: seed `store_role_permissions` (server) vs
// `lib/config/permissions.dart` (klien).
//
// Tujuan: "seed berubah tetapi Flutter tidak" (atau sebaliknya) menjadi merah
// di gate lokal, bukan temuan saat UAT. Kontrak: docs/PK04A_DESIGN.md §10.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import { createPhase2Database } from './phase2_helpers.mjs';

const dartUrl = new URL('../../lib/config/permissions.dart', import.meta.url);

/** Ambil blok `{ ... }` berimbang mulai dari indeks `{` pertama. */
function balancedBlock(source, startIndex) {
  const open = source.indexOf('{', startIndex);
  assert.ok(open >= 0, 'blok tidak ditemukan');
  let depth = 0;
  for (let i = open; i < source.length; i += 1) {
    if (source[i] === '{') depth += 1;
    if (source[i] === '}') {
      depth -= 1;
      if (depth === 0) return source.slice(open + 1, i);
    }
  }
  throw new Error('blok tidak seimbang');
}

/** Petakan konstanta (`posSell`) → nilai (`pos.sell`). */
function parseConstants(source) {
  const constants = new Map();
  for (const match of source.matchAll(
    /static const String (\w+) = '([^']*)';/g,
  )) {
    constants.set(match[1], match[2]);
  }
  return constants;
}

/** Petakan role → himpunan izin dari `rolePermissions`. */
function parseRolePermissions(source, constants) {
  const marker = source.indexOf('static const Map<String, List<String>> rolePermissions');
  assert.ok(marker >= 0, 'rolePermissions tidak ditemukan');
  const body = balancedBlock(source, marker);

  const roles = new Map();
  const rolePattern = /'(\w+)':\s*\[/g;
  for (const match of body.matchAll(rolePattern)) {
    const role = match[1];
    const listStart = match.index + match[0].length - 1;
    let depth = 0;
    let end = listStart;
    for (let i = listStart; i < body.length; i += 1) {
      if (body[i] === '[') depth += 1;
      if (body[i] === ']') {
        depth -= 1;
        if (depth === 0) {
          end = i;
          break;
        }
      }
    }
    const listBody = body.slice(listStart + 1, end);
    const permissions = new Set();
    for (const token of listBody.matchAll(/[A-Za-z_]\w*/g)) {
      const value = constants.get(token[0]);
      assert.ok(
        value !== undefined,
        `konstanta izin tidak dikenal di permissions.dart: ${token[0]}`,
      );
      permissions.add(value);
    }
    roles.set(role, permissions);
  }
  return roles;
}

function diffSets(left, right) {
  return [...left].filter((item) => !right.has(item)).sort();
}

test('PK-04a paritas: seed server = matriks klien (28 izin, 76 baris)', async () => {
  const { db } = await createPhase2Database();
  const serverRows = (
    await db.query(
      `SELECT role, permission FROM public.store_role_permissions ORDER BY 1, 2;`,
    )
  ).rows;

  const server = new Map();
  for (const row of serverRows) {
    if (!server.has(row.role)) server.set(row.role, new Set());
    server.get(row.role).add(row.permission);
  }

  const source = await readFile(dartUrl, 'utf8');
  const constants = parseConstants(source);
  const client = parseRolePermissions(source, constants);

  assert.deepEqual(
    [...client.keys()].sort(),
    [...server.keys()].sort(),
    'daftar peran harus sama',
  );

  for (const role of [...server.keys()].sort()) {
    const serverSet = server.get(role);
    const clientSet = client.get(role);
    assert.deepEqual(
      diffSets(serverSet, clientSet),
      [],
      `${role}: izin ada di server tetapi tidak di klien`,
    );
    assert.deepEqual(
      diffSets(clientSet, serverSet),
      [],
      `${role}: izin ada di klien tetapi tidak di server`,
    );
  }

  const allPermissions = new Set(serverRows.map((row) => row.permission));
  assert.equal(allPermissions.size, 28, 'jumlah izin unik');
  assert.equal(serverRows.length, 76, 'jumlah baris seed');
  assert.equal(
    new Set(serverRows.map((row) => row.role)).size,
    5,
    'jumlah peran',
  );

  // Setiap izin yang dikenal klien harus punya label untuk layar kelola akses.
  const labelsBody = balancedBlock(
    source,
    source.indexOf('static const Map<String, String> labels'),
  );
  const labelled = new Set(
    [...labelsBody.matchAll(/^\s*(\w+):/gm)].map((m) => constants.get(m[1])),
  );
  for (const permission of allPermissions) {
    assert.ok(
      labelled.has(permission),
      `label izin hilang di permissions.dart: ${permission}`,
    );
  }
});
