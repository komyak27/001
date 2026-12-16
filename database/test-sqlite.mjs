// Kjører fjordtek.sql i SQLite (node:sqlite) for å teste modellen og spørringene.
// T-SQL-spesifikke ting oversettes først: IDENTITY, NVARCHAR(MAX), N'...', GETDATE(), GO, USE.
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';

const src = readFileSync(new URL('./fjordtek.sql', import.meta.url), 'utf8');
const sql = src
  .replace(/^CREATE DATABASE.*$/gm, '').replace(/^USE .*$/gm, '').replace(/^GO\s*$/gm, '')
  .replace(/INT IDENTITY\(1,1\) PRIMARY KEY/g, 'INTEGER PRIMARY KEY')
  .replace(/NVARCHAR\(MAX\)/g, 'TEXT')
  .replace(/DEFAULT CAST\(GETDATE\(\) AS DATE\)/g, "DEFAULT (date('now'))")
  .replace(/(^|[^A-Za-z])N'/g, "$1'");

const db = new DatabaseSync(':memory:');
db.exec('PRAGMA foreign_keys = ON;');

// Del opp i setninger; husk siste kommentar som overskrift.
let heading = '', buf = '';
const stmts = [];
for (const line of sql.split('\n')) {
  const t = line.trim();
  if (t.startsWith('-- ') && !buf.trim()) { if (/^-- \d/.test(t)) heading = t.slice(3).replace(/\s*-+$/, ''); continue; }
  const code = line.replace(/\s+--\s.*$/, '');
  buf += code + '\n';
  if (code.trim().endsWith(';')) { stmts.push({ heading, sql: buf.trim() }); buf = ''; }
}

const show = rows => {
  if (!rows.length) return '(ingen rader)';
  const cols = Object.keys(rows[0]);
  const w = cols.map(c => Math.max(c.length, ...rows.map(r => String(r[c] ?? 'NULL').length)));
  const line = r => cols.map((c, i) => String(r[c] ?? 'NULL').padEnd(w[i])).join(' | ');
  return [line(Object.fromEntries(cols.map(c => [c, c]))), w.map(n => '-'.repeat(n)).join('-+-'), ...rows.map(line)].join('\n');
};

let last = '';
for (const s of stmts) {
  if (s.heading !== last) { console.log(`\n@@@ ${s.heading}`); last = s.heading; }
  const first = s.sql.split(/\s/)[0].toUpperCase();
  console.log('> ' + s.sql.replace(/\n\s*/g, '\n  '));
  try {
    if (first === 'SELECT') console.log(show(db.prepare(s.sql).all()));
    else { const r = db.prepare(s.sql).run(); console.log(`OK, rader påvirket: ${r.changes}`); }
  } catch (e) { console.log('FEIL: ' + e.message); }
}
console.log('\n@@@ Kontroll av struktur');
for (const t of ['Kunde', 'Ansatt', 'Sak', 'SakSamarbeid']) {
  const fk = db.prepare(`PRAGMA foreign_key_list(${t})`).all().map(f => `${f.from} -> ${f.table}.${f.to}`);
  const pk = db.prepare(`PRAGMA table_info(${t})`).all().filter(c => c.pk).map(c => c.name);
  const n = db.prepare(`SELECT COUNT(*) AS n FROM ${t}`).get().n;
  console.log(`${t.padEnd(13)} PK: ${pk.join(', ').padEnd(16)} FK: ${(fk.join(', ') || '-').padEnd(48)} rader: ${n}`);
}
