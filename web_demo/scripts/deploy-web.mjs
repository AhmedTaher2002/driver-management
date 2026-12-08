#!/usr/bin/env node
/**
 * Deploy the web preview, then prove the published page is whole.
 *
 * A blank white page is what a partial deployment looks like: index.html is
 * served, but the scripts and stylesheets it points at are missing. That is not
 * visible from the deploy command's own output, so this script checks the live
 * site instead of trusting the upload:
 *
 *   1. build the app
 *   2. publish dist/fleet-preview/browser to Cloudflare Pages (production)
 *   3. wait until the live index.html is the one just built
 *   4. fetch every script src and stylesheet href it references and require 200
 *      with a non-zero size
 *   5. ask the Worker for /api/health and require it to answer ok
 *
 * Any failure exits non-zero and prints exactly what is missing, so a broken
 * deploy cannot pass quietly.
 *
 *   node scripts/deploy-web.mjs [--site https://...] [--skip-build]
 */

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const APP = join(HERE, '..');
const DIST = join(APP, 'dist', 'fleet-preview', 'browser');
const PROJECT = 'driver-management';
const WRANGLER = join(APP, '..', 'backend', 'node_modules', '.bin', 'wrangler');

function arg(name, fallback) {
  const index = process.argv.indexOf(`--${name}`);
  return index >= 0 ? process.argv[index + 1] : fallback;
}

const SITE = (arg('site', 'https://driver-management.pages.dev') ?? '').replace(/\/+$/, '');
const SKIP_BUILD = process.argv.includes('--skip-build');

function step(text) {
  console.log(`\n== ${text}`);
}

function run(command, args, options = {}) {
  return execFileSync(command, args, {
    cwd: APP,
    stdio: ['ignore', 'inherit', 'inherit'],
    ...options,
  });
}

/** Local files index.html asks the browser to load. */
function assetPaths(html) {
  const found = new Set();
  const pattern = /(?:src|href)\s*=\s*"([^"]+)"/g;
  let match = pattern.exec(html);
  while (match) {
    const value = match[1];
    const local = !/^(?:[a-z]+:|\/\/|#|data:)/i.test(value);
    const isAsset = /\.(?:js|css|mjs|woff2?|ttf|svg|png|jpe?g|webp|ico)$/i.test(value);
    if (local && isAsset) found.add(value.startsWith('/') ? value : `/${value}`);
    match = pattern.exec(html);
  }
  return [...found];
}

async function fetchText(url) {
  const response = await fetch(url, { redirect: 'follow', headers: { 'cache-control': 'no-cache' } });
  const body = await response.text();
  return { status: response.status, body };
}

async function waitForBuild(builtIndex, timeoutMs = 120000) {
  const wanted = assetPaths(builtIndex).filter((path) => /\.js$/.test(path));
  const deadline = Date.now() + timeoutMs;
  let last = '';
  while (Date.now() < deadline) {
    const live = await fetchText(`${SITE}/?deploy-check=${Date.now()}`);
    last = live.body;
    if (live.status === 200 && wanted.every((path) => last.includes(path.replace(/^\//, '')))) {
      return last;
    }
    await new Promise((resolve) => setTimeout(resolve, 4000));
  }
  throw new Error(
    `the live index.html still does not reference the build that was just uploaded (${wanted.join(', ')})`,
  );
}

async function main() {
  if (!SKIP_BUILD) {
    step('build');
    run('npx', ['ng', 'build']);
  }

  const builtIndex = readFileSync(join(DIST, 'index.html'), 'utf8');
  const wanted = assetPaths(builtIndex);
  if (wanted.length === 0) {
    throw new Error('the built index.html references no scripts or stylesheets; refusing to deploy');
  }

  step('publish');
  const output = execFileSync(
    WRANGLER,
    [
      'pages',
      'deploy',
      DIST,
      '--project-name',
      PROJECT,
      '--branch',
      'main',
      '--commit-dirty=true',
    ],
    { cwd: APP, encoding: 'utf8' },
  );
  const url = /https:\/\/[a-z0-9]+\.driver-management\.pages\.dev/.exec(output);
  console.log(output.split('\n').filter((line) => line.trim()).slice(-2).join('\n'));
  if (url) console.log(`deployment: ${url[0]}`);

  step(`check the live page: ${SITE}`);
  const liveIndex = await waitForBuild(builtIndex);
  const liveAssets = assetPaths(liveIndex);
  const problems = [];

  for (const path of liveAssets) {
    const response = await fetch(`${SITE}${path}?deploy-check=${Date.now()}`, {
      headers: { 'cache-control': 'no-cache' },
    });
    const size = Number(response.headers.get('content-length') ?? 0);
    const body = response.ok ? await response.text() : '';
    const bytes = body.length;
    // _redirects sends anything unknown to index.html with a 200, so a missing
    // script comes back as a page of HTML: bytes, but not the script.
    const looksLikeHtml = /^\s*<!doctype html/i.test(body) || /^\s*<html/i.test(body);
    const ok = response.status === 200 && bytes > 0 && !looksLikeHtml;
    console.log(
      `  ${ok ? 'ok  ' : 'MISS'} ${path} -> ${response.status} ${bytes || size} bytes${looksLikeHtml ? ' (HTML, not the asset)' : ''}`,
    );
    if (!ok) {
      problems.push(
        looksLikeHtml
          ? `${path} answered with index.html instead of the file`
          : `${path} answered ${response.status} with ${bytes} bytes`,
      );
    }
  }

  step('check what the phone is allowed to cache');
  const indexHeaders = await fetch(`${SITE}/`, { headers: { 'cache-control': 'no-cache' } });
  const indexCache = String(indexHeaders.headers.get('cache-control') ?? '');
  const indexNoStore = /no-store/i.test(indexCache);
  console.log(`  ${indexNoStore ? 'ok  ' : 'FAIL'} index.html -> cache-control: ${indexCache || '(none)'}`);
  if (!indexNoStore) {
    problems.push(
      `index.html is cacheable (cache-control: ${indexCache || 'none'}); a phone could keep an old bundle and never see this deploy`,
    );
  }
  for (const path of liveAssets.filter((asset) => /\.(?:js|css)$/.test(asset))) {
    const response = await fetch(`${SITE}${path}`, { headers: { 'cache-control': 'no-cache' } });
    const cache = String(response.headers.get('cache-control') ?? '');
    const immutable =
      /immutable/i.test(cache) && /max-age=\d{5,}/i.test(cache) && !/no-store/i.test(cache);
    console.log(`  ${immutable ? 'ok  ' : 'WARN'} ${path} -> cache-control: ${cache || '(none)'}`);
    if (!immutable) {
      problems.push(`${path} is not served as an immutable hashed file (cache-control: ${cache || 'none'})`);
    }
  }

  const config = JSON.parse(readFileSync(join(DIST, 'config.json'), 'utf8'));
  const apiBase = String(config.apiBase ?? '').replace(/\/+$/, '');
  if (apiBase) {
    step(`check the API: ${apiBase}/api/health`);
    const health = await fetch(`${apiBase}/api/health`);
    const body = await health.json().catch(() => null);
    const ok = health.status === 200 && body?.ok === true;
    console.log(`  ${ok ? 'ok  ' : 'FAIL'} /api/health -> ${health.status} ${JSON.stringify(body)}`);
    if (!ok) problems.push(`the Worker health check answered ${health.status}`);
  } else {
    problems.push('config.json has no apiBase, so the page would talk to nothing');
  }

  if (liveAssets.filter((path) => /\.js$/.test(path)).length === 0) {
    problems.push('the live index.html references no scripts at all');
  }
  if (liveAssets.filter((path) => /\.css$/.test(path)).length === 0) {
    problems.push('the live index.html references no stylesheet at all');
  }

  if (problems.length > 0) {
    console.error(`\nDEPLOY FAILED: ${problems.length} problem(s) on ${SITE}`);
    for (const problem of problems) console.error(`  - ${problem}`);
    console.error('\nThe page would render blank or broken. Fix and deploy again.');
    process.exit(1);
  }
  console.log(`\nDEPLOY OK: ${liveAssets.length} assets and the API answered on ${SITE}`);
}

main().catch((error) => {
  console.error(`\nDEPLOY FAILED: ${error.message}`);
  process.exit(1);
});
