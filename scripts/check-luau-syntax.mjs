import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const localCompiler = path.join(root, '.tools', 'bin', 'luau-compile');
const compiler = process.env.LUAU_COMPILE || (fs.existsSync(localCompiler) ? localCompiler : 'luau-compile');
const scanRoots = ['src', 'tests', 'prototypes', 'test', 'QA/vendor/lune-test/src'];
const files = [];

function walk(directory) {
  if (!fs.existsSync(directory)) return;
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) walk(full);
    else if (entry.isFile() && /\.(lua|luau)$/i.test(entry.name)) files.push(full);
  }
}

for (const directory of scanRoots) walk(path.join(root, directory));
files.sort();

if (files.length === 0) {
  console.error('No Luau source files found; refusing to report a syntax pass.');
  process.exit(1);
}

const failures = [];
for (const file of files) {
  const result = spawnSync(compiler, [file], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (result.error || result.status !== 0) {
    failures.push({
      file: path.relative(root, file),
      status: result.status,
      error: result.error ? String(result.error) : null,
      output: [result.stdout, result.stderr].filter(Boolean).join('\n'),
    });
  }
}

const artifactDirectory = path.join(root, '.artifacts', 'qa');
fs.mkdirSync(artifactDirectory, { recursive: true });
fs.writeFileSync(
  path.join(artifactDirectory, 'luau-syntax.json'),
  JSON.stringify({ files: files.length, passed: files.length - failures.length, failures }, null, 2) + '\n'
);

if (failures.length > 0) {
  for (const failure of failures) {
    console.error('FAIL ' + failure.file);
    if (failure.output) console.error(failure.output);
  }
  process.exit(1);
}
console.log('PASS Luau syntax compilation: ' + files.length + ' files');
