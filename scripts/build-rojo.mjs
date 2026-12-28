import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const localRojo = path.join(root, '.tools', 'bin', 'rojo');
const rojo = process.env.ROJO_BIN || (fs.existsSync(localRojo) ? localRojo : 'rojo');
const outputDirectory = path.join(root, '.artifacts', 'rojo');
fs.mkdirSync(outputDirectory, { recursive: true });

const projects = [
  ['default.project.json', 'junction.rbxlx'],
  ['match.project.json', 'matchplace.rbxlx'],
  ['test.project.json', 'tests.rbxlx'],
];
const results = [];

for (const [project, output] of projects) {
  const outputPath = path.join(outputDirectory, output);
  console.log('BUILD ' + project + ' -> ' + outputPath);
  const result = spawnSync(rojo, ['build', project, '-o', outputPath], {
    encoding: 'utf8',
    maxBuffer: 16 * 1024 * 1024,
  });
  const passed = !result.error && result.status === 0 &&
    fs.existsSync(outputPath) && fs.statSync(outputPath).size > 0;
  results.push({
    project,
    output,
    status: passed ? 'passed' : 'failed',
    exitCode: result.status,
    outputBytes: fs.existsSync(outputPath) ? fs.statSync(outputPath).size : 0,
    error: result.error ? String(result.error) : null,
    log: [result.stdout, result.stderr].filter(Boolean).join('\n'),
  });
  if (result.stdout) process.stdout.write(result.stdout);
  if (result.stderr) process.stderr.write(result.stderr);
  console.log((passed ? 'PASS ' : 'FAIL ') + 'Rojo build: ' + project);
}

fs.writeFileSync(
  path.join(outputDirectory, 'builds.json'),
  JSON.stringify({ total: results.length, passed: results.filter((x) => x.status === 'passed').length, failed: results.filter((x) => x.status === 'failed').length, results }, null, 2) + '\n'
);
if (results.some((x) => x.status !== 'passed')) process.exit(1);
