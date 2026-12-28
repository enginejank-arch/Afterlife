import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const projectFiles = ['default.project.json', 'match.project.json', 'test.project.json'];
const errors = [];
const reports = [];
const projectData = new Map();

function collectMappings(node, output = []) {
  if (!node || typeof node !== 'object') return output;
  if (typeof node.$path === 'string') {
    output.push({ path: node.$path, className: typeof node.$className === 'string' ? node.$className : null });
  }
  for (const [key, value] of Object.entries(node)) {
    if (key !== '$path') collectMappings(value, output);
  }
  return output;
}

function walkFiles(directory) {
  if (!fs.existsSync(directory)) return [];
  const output = [];
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) output.push(...walkFiles(full));
    else if (entry.isFile()) output.push(path.relative(root, full).split(path.sep).join('/'));
  }
  return output;
}

for (const projectFile of projectFiles) {
  const absoluteProject = path.join(root, projectFile);
  if (!fs.existsSync(absoluteProject)) {
    errors.push(projectFile + ': missing project file');
    continue;
  }

  let project;
  try {
    project = JSON.parse(fs.readFileSync(absoluteProject, 'utf8'));
  } catch (error) {
    errors.push(projectFile + ': invalid JSON: ' + String(error));
    continue;
  }

  const mappings = collectMappings(project.tree);
  const mappedPaths = mappings.map((mapping) => mapping.path);
  const duplicates = [...new Set(mappedPaths.filter((item, index) => mappedPaths.indexOf(item) !== index))];

  for (const mapping of mappings) {
    const inferredClass = mapping.path.endsWith('.server.lua')
      ? 'Script'
      : mapping.path.endsWith('.client.lua')
        ? 'LocalScript'
        : mapping.path.endsWith('.lua') || mapping.path.endsWith('.luau')
          ? 'ModuleScript'
          : null;
    if (mapping.className && inferredClass && mapping.className === inferredClass) {
      errors.push(projectFile + ': redundant $className ' + mapping.className + ' on file mapping ' + mapping.path);
    }
  }

  for (const mappedPath of mappedPaths) {
    const absolutePath = path.resolve(root, mappedPath);
    const relative = path.relative(root, absolutePath);
    if (relative.startsWith('..') || path.isAbsolute(relative)) {
      errors.push(projectFile + ': path escapes repository: ' + mappedPath);
      continue;
    }
    if (!fs.existsSync(absolutePath)) errors.push(projectFile + ': mapped path does not exist: ' + mappedPath);
  }

  if (duplicates.length > 0) errors.push(projectFile + ': duplicate $path mappings: ' + duplicates.join(', '));

  if (projectFile !== 'test.project.json') {
    const leaked = mappedPaths.filter((item) =>
      item === 'tests' || item.startsWith('tests/') ||
      item === 'test' || item.startsWith('test/') ||
      item === 'QA' || item.startsWith('QA/') ||
      item === '.tools' || item.startsWith('.tools/')
    );
    if (leaked.length > 0) errors.push(projectFile + ': test-only paths leaked into production project: ' + leaked.join(', '));
  }

  projectData.set(projectFile, { project, mappedPaths });
  reports.push({ project: projectFile, mappingCount: mappedPaths.length, duplicates });
}

const testData = projectData.get('test.project.json');
let registeredTests = [];
let testSources = [];
if (testData) {
  registeredTests = testData.mappedPaths.filter((item) => item.startsWith('tests/') && item.endsWith('.server.lua'));
  testSources = walkFiles(path.join(root, 'tests'))
    .filter((item) => item.endsWith('.server.lua'))
    .sort();

  const registeredSet = new Set(registeredTests);
  const sourceSet = new Set(testSources);
  const missing = registeredTests.filter((item) => !sourceSet.has(item));
  const unregistered = testSources.filter((item) => !registeredSet.has(item));
  const duplicates = [...new Set(registeredTests.filter((item, index) => registeredTests.indexOf(item) !== index))];

  if (missing.length > 0) errors.push('test.project.json maps missing test files: ' + missing.join(', '));
  if (unregistered.length > 0) errors.push('test scripts are not registered in test.project.json: ' + unregistered.join(', '));
  if (duplicates.length > 0) errors.push('test.project.json has duplicate test registrations: ' + duplicates.join(', '));
  if (registeredTests.length === 0) errors.push('test.project.json registers no server test scripts');
}

const coverageFile = path.join(root, 'QA', 'coverage-contracts.json');
let coverageSummary = [];
if (fs.existsSync(coverageFile) && testData) {
  const coverage = JSON.parse(fs.readFileSync(coverageFile, 'utf8'));
  const registered = new Set(registeredTests);
  for (const [area, contract] of Object.entries(coverage.areas || {})) {
    const required = contract.required || [];
    const absent = required.filter((name) => !registered.has('tests/' + name));
    coverageSummary.push({ area, owner: contract.owner, required: required.length, absent });
    if (absent.length > 0) errors.push('coverage contract ' + area + ' (' + contract.owner + ') missing registered suites: ' + absent.join(', '));
  }
  for (const [agent, contract] of Object.entries(coverage.crossAgentContracts || {})) {
    const required = contract.required || [];
    const absent = required.filter((name) => !registered.has('tests/' + name));
    coverageSummary.push({ area: 'cross-agent-' + agent, owner: contract.owner, required: contract.required.length, absent });
    if (absent.length > 0) errors.push('cross-agent contract ' + agent + ' missing registered suites: ' + absent.join(', '));
  }
}

const artifactDirectory = path.join(root, '.artifacts', 'qa');
fs.mkdirSync(artifactDirectory, { recursive: true });
const audit = {
  generatedAt: new Date().toISOString(),
  commit: process.env.GITHUB_SHA || null,
  projects: reports,
  registeredTestCount: registeredTests.length,
  sourceTestCount: testSources.length,
  coverage: coverageSummary,
  errors,
};
fs.writeFileSync(path.join(artifactDirectory, 'project-audit.json'), JSON.stringify(audit, null, 2) + '\n');
const inventory = [
  '# Executable test inventory',
  '',
  'Generated from test.project.json. Registration is not execution evidence.',
  '',
  'Registered server scripts: ' + registeredTests.length,
  '',
  ...registeredTests.slice().sort().map((item) => '- ' + item),
  '',
].join('\n');
fs.writeFileSync(path.join(artifactDirectory, 'test-inventory.md'), inventory);

for (const report of reports) {
  console.log('PASS ' + report.project + ': ' + report.mappingCount + ' mapped paths; no duplicate paths');
}
console.log('Test registration: ' + registeredTests.length + ' mapped / ' + testSources.length + ' source scripts');
for (const item of coverageSummary) {
  console.log((item.absent.length === 0 ? 'PASS ' : 'FAIL ') + item.area + ' (' + item.owner + '): ' + item.required + ' required suites');
}
if (errors.length > 0) {
  for (const error of errors) console.error('ERROR ' + error);
  process.exitCode = 1;
} else {
  console.log('PASS all Rojo paths exist; test registration is exact; required cross-agent coverage is present');
}
