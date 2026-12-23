const test = require('node:test');
const assert = require('node:assert/strict');
const { verifyJwt, signJwt } = require('../server');

test('verifyJwt returns null for malformed or corrupted tokens without throwing', () => {
  assert.equal(verifyJwt('not-a-jwt'), null);
  assert.equal(verifyJwt('a.b.c'), null);
  const valid = signJwt({ sub: 'usr_1', role: 'admin', tv: 1 }, 60);
  const tampered = valid.slice(0, -1) + (valid.endsWith('a') ? 'b' : 'a');
  assert.equal(verifyJwt(tampered), null);
  assert.ok(verifyJwt(valid));
});
