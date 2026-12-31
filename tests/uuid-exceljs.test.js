const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');

// Regression: exceljs must not pull in the old uuid@8 (moderate advisories).
// The root "overrides" entry forces uuid >= 11 for every dependent.
test('uuid used by exceljs is >= 11 and generates valid v4 ids', () => {
  const exceljsDir = path.dirname(require.resolve('exceljs/package.json'));
  const uuidPkg = require(require.resolve('uuid/package.json', { paths: [exceljsDir] }));
  const major = Number(uuidPkg.version.split('.')[0]);
  assert.ok(major >= 11, `uuid ${uuidPkg.version} resolved for exceljs, expected >= 11`);

  const { v4, validate, version } = require(require.resolve('uuid', { paths: [exceljsDir] }));
  const id = v4();
  assert.ok(validate(id));
  assert.equal(version(id), 4);
});
