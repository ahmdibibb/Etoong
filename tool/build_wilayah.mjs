// Membangun assets/data/wilayah.json dari basis kode wilayah Kemendagri.
//
// Sumber: cahyadsn/wilayah db/wilayah_level_1_2.sql, yang menyatakan dirinya
// mengikuti Kepmendagri No 300.2.2-2138 Tahun 2025. Berkas sumber diunduh
// lebih dulu (lihat docs/PK05_DESIGN.md bagian 8) lalu dibaca di sini.
//
// Pemakaian:
//   node tool/build_wilayah.mjs <berkas-sumber.sql>
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname } from 'node:path';

const ACRONYMS = new Set(['DKI', 'DI', 'DIY', 'NTB', 'NTT', 'RI']);

function titleCase(name) {
  return name
    .toLowerCase()
    .split(/\s+/)
    .filter(Boolean)
    .map((word) => {
      const upper = word.toUpperCase();
      if (ACRONYMS.has(upper)) return upper;
      const lower = word.toLowerCase();
      return lower.charAt(0).toUpperCase() + lower.slice(1);
    })
    .join(' ');
}

const source = process.argv[2];
if (!source) {
  console.error('Pemakaian: node tool/build_wilayah.mjs <berkas-sumber.sql>');
  process.exit(1);
}

const sql = await readFile(source, 'utf8');
const rowPattern = /\('(\d{2}(?:\.\d{2})?)','((?:[^'\\]|\\.)*)'/g;

const provinces = new Map();
const regencies = [];

for (const match of sql.matchAll(rowPattern)) {
  const code = match[1];
  const name = match[2].replace(/\\'/g, "'");
  if (/^\d{2}$/.test(code)) {
    provinces.set(code, titleCase(name));
  } else if (/^\d{2}\.\d{2}$/.test(code)) {
    regencies.push({ code, name: titleCase(name) });
  }
}

const provinceList = [...provinces.entries()]
  .sort(([a], [b]) => a.localeCompare(b))
  .map(([code, name]) => ({ code, name, regencies: [] }));

const byCode = new Map(provinceList.map((province) => [province.code, province]));
for (const regency of regencies.sort((a, b) => a.code.localeCompare(b.code))) {
  const province = byCode.get(regency.code.slice(0, 2));
  if (!province) {
    console.error(`Kabupaten/kota tanpa provinsi: ${regency.code} ${regency.name}`);
    process.exit(1);
  }
  province.regencies.push(regency);
}

const payload = {
  source:
    'Kepmendagri No 300.2.2-2138 Tahun 2025 melalui cahyadsn/wilayah db/wilayah_level_1_2.sql (MIT)',
  retrieved: new Date().toISOString().slice(0, 10),
  note: 'Nama mengikuti daftar resmi; hanya huruf pertama tiap kata yang diubah menjadi kapital.',
  provinces: provinceList,
};

const target = new URL('../assets/data/wilayah.json', import.meta.url);
await mkdir(dirname(target.pathname.replace(/^\/([A-Za-z]:)/, '$1')), {
  recursive: true,
});
await writeFile(target, `${JSON.stringify(payload)}\n`, 'utf8');

const totalRegencies = provinceList.reduce(
  (total, province) => total + province.regencies.length,
  0,
);
console.log(
  `wilayah.json: ${provinceList.length} provinsi, ${totalRegencies} kabupaten/kota`,
);