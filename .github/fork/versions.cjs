// Reads the fork's tags (dv-<version>) on stdin and prints the newest tag and the
// version for the next build of the upstream version given as the argument,
// separated by a space. Usage: git tag --list 'dv-*' | node versions.cjs <upstream version>
//
// A fork version keeps upstream's major and minor and counts builds in the patch:
// upstream 1.5.4 gives 1.5.401, 1.5.402 and so on. Each build is then a plain patch
// update, which Kontor's Dependabot and auto-merge handle like any other, and
// upstream's next patch, 1.5.5, continues at 1.5.501.
const fs = require('node:fs');

const BUILDS_PER_RELEASE = 100;
const parse = (version) => {
	const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(version);
	if (!match) {
		throw new Error(`not a plain version: ${version}`);
	}
	return match.slice(1).map(Number);
};

const [major, minor, patch] = parse(process.argv[2]);
const tags = fs
	.readFileSync(0, 'utf8')
	.split('\n')
	.filter((tag) => /^dv-\d+\.\d+\.\d+$/.test(tag))
	.map((tag) => ({ tag, version: parse(tag.slice(3)) }))
	.sort(
		(a, b) =>
			a.version[0] - b.version[0] || a.version[1] - b.version[1] || a.version[2] - b.version[2],
	);

const builds = tags
	.map(({ version }) => version)
	.filter(
		([ma, mi, pa]) => ma === major && mi === minor && Math.floor(pa / BUILDS_PER_RELEASE) === patch,
	)
	.map(([, , pa]) => pa % BUILDS_PER_RELEASE);
const build = Math.max(0, ...builds) + 1;
if (build >= BUILDS_PER_RELEASE) {
	throw new Error(`${BUILDS_PER_RELEASE - 1} builds of ${process.argv[2]} are used up`);
}

console.log(`${tags.at(-1)?.tag ?? '-'} ${major}.${minor}.${patch * BUILDS_PER_RELEASE + build}`);
