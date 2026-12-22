const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const cache = new Map();
function load(name) {
  if (cache.has(name)) return cache.get(name);
  const filename = path.join(__dirname, '..', 'utils', `${name.slice(2)}.ts`);
  const source = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
  }).outputText;
  const exports = {};
  cache.set(name, exports);
  vm.runInNewContext(source, { exports, require: load, console }, { filename });
  return exports;
}

const { parseWKTGeometry } = load('./wktParser');
const { mercator } = load('./polygonPath');
const { getRulePreviewViewport } = load('./ruleMapPreview');
const { getAnnotationColor } = load('./annotationColor');

test('fits all polygon parts while retaining the geometry holes', () => {
  const geometry = parseWKTGeometry('MULTIPOLYGON (((10 10, 20 10, 20 20, 10 10), (12 12, 14 12, 14 14, 12 12)), ((25 15, 30 15, 30 25, 25 15)))');
  const viewport = getRulePreviewViewport(geometry.polygons, 480, 256);
  assert(viewport.zoom > 0);
  assert.equal(geometry.polygons[0].holes.length, 1);

  const [centerX, centerY] = mercator(...viewport.center);
  const scale = 256 * 2 ** viewport.zoom;
  for (const polygon of geometry.polygons) {
    for (const point of polygon.outer) {
      const [x, y] = mercator(...point);
      assert(Math.abs(x - centerX) * scale <= 216.01);
      assert(Math.abs(y - centerY) * scale <= 104.01);
    }
  }
});

test('uses a world view for dateline-crossing and inverted polygons', () => {
  for (const wkt of [
    'POLYGON ((170 10, -170 10, -170 20, 170 10))',
    'POLYGON ((-180 -85, 180 -85, 180 85, -180 85, -180 -85), (0 0, 10 0, 10 10, 0 0))',
  ]) {
    const viewport = getRulePreviewViewport([parseWKTGeometry(wkt)], 480, 256);
    assert.deepEqual(Array.from(viewport.center), [0, 0]);
    assert.equal(viewport.zoom, 0);
  }
});

test('rejects empty or non-finite preview bounds', () => {
  assert.equal(getRulePreviewViewport([], 480, 256), null);
  assert.equal(getRulePreviewViewport([{ outer: [[0, Infinity]], holes: [] }], 480, 256), null);
});

test('uses project vocabulary colors and appropriate fallbacks', () => {
  const vocabulary = [{ term: 'SUSPICIOUS', color: '#123456' }];
  assert.equal(getAnnotationColor('suspicious', vocabulary), '#123456');
  assert.equal(getAnnotationColor('native', vocabulary), '#6b7280');
  assert.equal(getAnnotationColor('native', []), '#22c55e');
  assert.equal(getAnnotationColor('native', undefined), '#6b7280');
});
