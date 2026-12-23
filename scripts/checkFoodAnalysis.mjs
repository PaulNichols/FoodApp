import assert from 'node:assert/strict';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';

// Exercise the configured model and the real pipeline without touching the checkout.
const previous = process.cwd();
const sandbox = await mkdtemp(path.join(tmpdir(), 'food-check-'));
try {
  process.chdir(sandbox);
  const date = new Date(Date.now() - 86400000).toISOString().slice(0, 10);
  const month = date.slice(0, 7).replace('-', '/');
  const file = `data/${month}/${date}.json`;
  const photoPath = `photos/${month}/${date}/sample.webp`;
  const manual = { source: 'manual', itemName: 'Water', calories: 0 };
  await mkdir(path.dirname(file), { recursive: true });
  await mkdir(path.dirname(photoPath), { recursive: true });
  // A single white pixel. The serving description supplies the food details.
  await writeFile(photoPath, Buffer.from('UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA', 'base64'));
  await writeFile(file, JSON.stringify({
    date, timezone: 'Australia/Brisbane',
    meals: [{ slot: 'breakfast', label: 'Breakfast', usedDefault: true, ingredients: ['40 g oats'] }],
    snacks: [{ id: 'fruit', servingDescription: '1 medium apple', photoPath }, { id: 'drink', analysis: manual }],
  }));

  await import('./analyzeFoodLogs.mjs');
  const original = await readFile(file, 'utf8');
  const { meals, snacks } = JSON.parse(original);
  assert.deepEqual(snacks[1].analysis, manual);
  for (const entry of [meals[0], snacks[0]]) {
    assert.ok(entry.analysis?.itemName && entry.analysis.inputHash && entry.analysis.calories > 0);
  }
  await import('./analyzeFoodLogs.mjs?repeat');
  assert.equal(await readFile(file, 'utf8'), original);
  await import('./cleanupFoodRetention.mjs');
  await import('./buildFoodSummary.mjs');
  const { totals } = JSON.parse(await readFile('data/codex-food-summary.json', 'utf8'));
  assert.equal(totals.loggedDays, 1);
  assert.equal(totals.manualAnalysisItems, 1);
  assert.equal(totals.unanalysedItems, 0);
  console.log('Meal, image input, manual entry, repeat run and summary checks passed.');
} finally {
  process.chdir(previous);
  await rm(sandbox, { recursive: true, force: true });
}
