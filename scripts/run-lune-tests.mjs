import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';

const root = process.cwd();
const project = JSON.parse(fs.readFileSync(path.join(root, 'test.project.json'), 'utf8'));
const paths = [];

function collect(node) {
  if (!node || typeof node !== 'object') return;
  if (typeof node.$path === 'string' && node.$path.startsWith('tests/') && node.$path.endsWith('.server.lua')) {
    paths.push(node.$path);
  }
  for (const [key, value] of Object.entries(node)) if (key !== '$path') collect(value);
}

collect(project.tree);
const uniquePaths = [...new Set(paths)].sort();
if (uniquePaths.length !== paths.length) {
  console.error('Duplicate registered test paths found; refusing to run an ambiguous inventory.');
  process.exit(1);
}
if (uniquePaths.length === 0) {
  console.error('No registered server scripts found; refusing to report test success.');
  process.exit(1);
}

const localLune = path.join(root, '.tools', 'bin', 'lune');
const lune = process.env.LUNE_BIN || (fs.existsSync(localLune) ? localLune : 'lune');
const runner = process.env.LUNE_TEST_RUNNER || path.join(root, '.tools', 'bin', 'lune-test.luau');
if (!fs.existsSync(runner)) {
  console.error('Missing pinned lune-test runner: ' + runner);
  process.exit(1);
}

const concurrency = Math.max(1, Math.min(8, Number.parseInt(process.env.QA_TEST_CONCURRENCY || '4', 10) || 4));
const logDirectory = path.join(root, '.artifacts', 'qa', 'test-logs');
fs.mkdirSync(logDirectory, { recursive: true });

function classifyFailure(output) {
  if (output.includes('Unsupported fake instance type')) return 'blocked:unsupported-fake-instance-class';
  if (output.includes('_assertManagedThread') || output.includes('top-level execution yielded while waiting') || output.includes('yielded while waiting')) return 'blocked:lune-scheduler-emulation';
  if (output.includes('syntax error:') || output.includes('SyntaxError:')) return 'failed:source-syntax';
  if (output.includes('table is already frozen') || output.includes('attempt to modify a readonly table') || output.includes('attempt to modify a read-only table')) return 'failed:table-freeze-or-immutability';
  if (output.includes('FAIL ') || /expected .*, got /.test(output)) return 'failed:assertion-or-contract';
  return 'failed:runtime';
}

function runOne(testPath) {
  return new Promise((resolve) => {
    const args = ['run', runner, '--manifest', 'test/manifest.lua', './' + testPath];
    const child = spawn(lune, args, { cwd: root, stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    child.stdout.setEncoding('utf8');
    child.stderr.setEncoding('utf8');
    child.stdout.on('data', (chunk) => { stdout += chunk; });
    child.stderr.on('data', (chunk) => { stderr += chunk; });
    child.on('error', (error) => {
      const log = 'SPAWN_ERROR: ' + String(error) + '\n';
      fs.writeFileSync(path.join(logDirectory, path.basename(testPath) + '.log'), log);
      resolve({ test: testPath, status: 'failed', classification: 'failed:spawn', exitCode: null, error: String(error) });
    });
    child.on('close', (code, signal) => {
      const output = stdout + (stderr ? '\n[stderr]\n' + stderr : '');
      fs.writeFileSync(path.join(logDirectory, path.basename(testPath) + '.log'), output);
      const explicitBlock = output.match(/LUNE_TEST_BLOCKED:\s*([^\r\n]+)/);
      const classification = explicitBlock
        ? 'blocked:explicit-engine-capability:' + explicitBlock[1]
        : (code === 0 ? 'passed' : classifyFailure(output));
      resolve({
        test: testPath,
        status: explicitBlock ? 'blocked' : (code === 0 ? 'passed' : (classification.startsWith('blocked:') ? 'blocked' : 'failed')),
        classification,
        exitCode: code,
        signal,
        error: null,
      });
    });
  });
}

const results = new Array(uniquePaths.length);
let nextIndex = 0;
async function worker() {
  while (true) {
    const index = nextIndex++;
    if (index >= uniquePaths.length) return;
    const testPath = uniquePaths[index];
    console.log('RUN ' + testPath);
    results[index] = await runOne(testPath);
    console.log((results[index].status === 'passed' ? 'PASS ' : results[index].status === 'blocked' ? 'BLOCKED ' : 'FAIL ') + testPath);
  }
}

await Promise.all(Array.from({ length: Math.min(concurrency, uniquePaths.length) }, () => worker()));
const summary = {
  runner: 'lune-test 0.3.2 / Lune 0.11.2',
  executionEnvironment: 'Lune Roblox-API emulation; not Roblox Studio',
  concurrency,
  total: results.length,
  passed: results.filter((item) => item.status === 'passed').length,
  failed: results.filter((item) => item.status === 'failed').length,
  blocked: results.filter((item) => item.status === 'blocked').length,
  classifications: results.reduce((counts, item) => {
    const key = item.classification || 'failed:unknown';
    counts[key] = (counts[key] || 0) + 1;
    return counts;
  }, {}),
  results,
};
fs.writeFileSync(
  path.join(root, '.artifacts', 'qa', 'lune-test-results.json'),
  JSON.stringify(summary, null, 2) + '\n'
);
console.log('Lune script test summary: ' + summary.passed + '/' + summary.total + ' passed; ' + summary.failed + ' failed; ' + summary.blocked + ' blocked by emulator limitations');
if (summary.failed > 0 || summary.blocked > 0) process.exit(1);
