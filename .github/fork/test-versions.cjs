const assert = require('node:assert/strict');
const { test } = require('node:test');
const { nextVersion } = require('./versions.cjs');

test('the first build of an upstream release', () => {
	assert.equal(nextVersion('1.5.4', []), '1.5.401');
});

test('another build of the same upstream release', () => {
	assert.equal(nextVersion('1.5.4', ['1.5.401', '1.5.402']), '1.5.403');
});

test('an upstream patch release starts over', () => {
	assert.equal(nextVersion('1.5.5', ['1.5.401', '1.5.402']), '1.5.501');
});

test('an upstream minor release starts over', () => {
	assert.equal(nextVersion('1.6.0', ['1.5.401']), '1.6.1');
});

test('an upstream major release starts over, which Kontor reviews by hand', () => {
	assert.equal(nextVersion('2.0.0', ['1.5.401']), '2.0.1');
});

test('builds run out after 99 of one upstream release', () => {
	assert.throws(() => nextVersion('1.5.4', ['1.5.499']), /used up/);
});
