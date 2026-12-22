// Every table the migrations create is in the weekly backup, or is left out
// on purpose.
//   node --test "test/js/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { FILES, LEFT_OUT, TABLES } from '../../supabase/functions/weekly-backup/tables.ts';

const dir = new URL('../../supabase/migrations/', import.meta.url);
const tables = new Set();
const fileColumns = new Set();
for (const name of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) {
  const sql = readFileSync(new URL(name, dir), 'utf8').replace(/--.*$/gm, '');
  const steps = /(create|drop|alter) table (?:if (?:not )?exists )?(?:only )?(?:public\.)?(\w+)([^;]*)/gi;
  for (const [, verb, table, rest] of sql.matchAll(steps)) {
    if (/create/i.test(verb)) tables.add(table);
    if (/drop/i.test(verb)) tables.delete(table);
    for (const [, column] of rest.matchAll(/\b(\w*(?:photo|storage)_path)\s+text/gi)) {
      fileColumns.add(`${table}.${column}`);
    }
  }
}

test('no table is forgotten', () => {
  const known = [...Object.keys(TABLES), ...Object.keys(LEFT_OUT)];
  assert.deepEqual([...tables].filter((t) => !known.includes(t)).sort(), []);
});

test('the lists name only tables that exist, each once', () => {
  const known = [...Object.keys(TABLES), ...Object.keys(LEFT_OUT)];
  assert.deepEqual(known.filter((t) => !tables.has(t)), []);
  assert.equal(new Set(known).size, known.length);
});

test('no uploaded file is forgotten', () => {
  assert.ok(fileColumns.size >= 6);
  const backed = FILES.map(([, table, column]) => `${table}.${column}`);
  assert.deepEqual([...fileColumns].filter((c) => !backed.includes(c)).sort(), []);
});
