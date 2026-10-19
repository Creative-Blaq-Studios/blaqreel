// Opens the editor in the system Chrome and saves screenshots, to look at
// before calling something done.
//   node scripts/shot.mjs [url] [out-dir] [--steps=<file.mjs>]
// A steps file exports `default async (page, shot) => {}`; `shot(name)`
// saves `<out-dir>/<name>.png`.
import { mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { chromium } from 'playwright-core';

const args = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const steps = process.argv.find((a) => a.startsWith('--steps='))?.slice(8);
const url = args[0] ?? 'http://localhost:4455/';
const out = resolve(args[1] ?? 'shots');
mkdirSync(out, { recursive: true });

const browser = await chromium.launch({ channel: 'chrome', headless: true, args: ['--autoplay-policy=no-user-gesture-required'] });
const page = await browser.newPage({ viewport: { width: 1600, height: 1000 }, deviceScaleFactor: 1 });
const logs = [];
page.on('console', (m) => logs.push(`[${m.type()}] ${m.text()}`));
page.on('pageerror', (e) => logs.push(`[pageerror] ${e.message}`));
const shot = async (name) => {
  const path = `${out}/${name}.png`;
  await page.screenshot({ path });
  console.log('saved', path);
};
await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 180000 });
if (steps) {
  const run = (await import(pathToFileURL(resolve(steps)).href)).default;
  await run(page, shot);
} else {
  await page.waitForTimeout(4000);
  await shot('editor');
}
const errors = logs.filter((l) => /error/i.test(l));
if (errors.length) console.log(errors.join('\n'));
await browser.close();
