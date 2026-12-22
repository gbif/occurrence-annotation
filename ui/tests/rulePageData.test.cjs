const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const filename = path.join(__dirname, '..', 'utils', 'rulePageData.ts');
const source = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;

function load(fetch, exportName = 'fetchRulePageJson') {
  const exports = {};
  vm.runInNewContext(source, { exports, fetch }, { filename });
  return exports[exportName];
}

test('loads rule data and forwards the cancellation signal', async () => {
  const signal = new AbortController().signal;
  const fetchRulePageJson = load(async (url, options) => {
    assert.equal(url, '/rule/123');
    assert.equal(options.signal, signal);
    return { ok: true, text: async () => '{"id":123}' };
  });
  const result = await fetchRulePageJson('/rule/123', signal);
  assert.equal(result.id, 123);
});

test('accepts empty single-rule responses but rejects empty related data', async () => {
  for (const body of ['', 'null']) {
    const fetchRulePageJson = load(async () => ({ ok: true, text: async () => body }));
    assert.equal(await fetchRulePageJson('/rule/123', new AbortController().signal, true), null);
    await assert.rejects(fetchRulePageJson('/rule/123/comment', new AbortController().signal), /Empty response/);
  }
});

test('surfaces HTTP and invalid JSON errors', async () => {
  const httpError = load(async () => ({ ok: false, status: 503 }));
  await assert.rejects(httpError('/rule/123', new AbortController().signal), /HTTP 503/);
  const invalidJson = load(async () => ({ ok: true, text: async () => '{' }));
  await assert.rejects(invalidJson('/rule/123', new AbortController().signal), /JSON/);
});

test('posts trimmed comments with GBIF authentication', async () => {
  const postRuleComment = load(async (url, options) => {
    assert.equal(url, '/rule/123/comment');
    assert.equal(options.method, 'POST');
    assert.equal(options.headers.Authorization, 'Basic test-credentials');
    assert.equal(options.headers['Content-Type'], 'application/json');
    assert.equal(options.body, '{"comment":"A comment"}');
    return { ok: true };
  }, 'postRuleComment');
  await postRuleComment('/rule/123/comment', 'test-credentials', '  A comment  ');
});

test('rejects empty or unauthenticated comments before making a request', async () => {
  let requests = 0;
  const postRuleComment = load(async () => { requests++; }, 'postRuleComment');
  await assert.rejects(postRuleComment('/rule/123/comment', 'test-credentials', '  '), /empty/);
  await assert.rejects(postRuleComment('/rule/123/comment', null, 'A comment'), /log in/);
  assert.equal(requests, 0);
});

test('surfaces comment API failures', async () => {
  for (const [status, message] of [
    [401, /Authentication failed/],
    [403, /Permission denied/],
    [404, /Rule not found/],
    [503, /HTTP 503/],
  ]) {
    const postRuleComment = load(async () => ({ ok: false, status }), 'postRuleComment');
    await assert.rejects(postRuleComment('/rule/123/comment', 'test-credentials', 'A comment'), message);
  }
});
