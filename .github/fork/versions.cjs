// Prints the version for the next build of the upstream version given as the
// argument, from the versions npm has published of the fork package, which come
// as npm view's JSON on stdin. Usage: npm view <package> versions --json | node versions.cjs <upstream version>
//
// A fork version keeps upstream's major and minor and counts builds in the patch:
// upstream 1.5.4 gives 1.5.401, 1.5.402 and so on, and upstream's next patch,
// 1.5.5, continues at 1.5.501. Each build is then a plain patch update, which
// Kontor's Dependabot and auto-merge handle like any other.
const fs = require('node:fs');

const BUILDS_PER_RELEASE = 100;

const parse = (version) => {
	const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(version);
	if (!match) {
		throw new Error(`not a plain version: ${version}`);
	}
	return match.slice(1).map(Number);
};

function nextVersion(upstream, published) {
	const [major, minor, patch] = parse(upstream);
	const builds = published
		.filter((version) => /^\d+\.\d+\.\d+$/.test(version))
		.map(parse)
		.filter(
			([ma, mi, pa]) =>
				ma === major && mi === minor && Math.floor(pa / BUILDS_PER_RELEASE) === patch,
		)
		.map(([, , pa]) => pa % BUILDS_PER_RELEASE);
	const build = Math.max(0, ...builds) + 1;
	if (build >= BUILDS_PER_RELEASE) {
		throw new Error(`${BUILDS_PER_RELEASE - 1} builds of ${upstream} are used up`);
	}
	return `${major}.${minor}.${patch * BUILDS_PER_RELEASE + build}`;
}

module.exports = { nextVersion };

if (require.main === module) {
	const input = fs.readFileSync(0, 'utf8').trim();
	// npm view prints a single version as a string and several as an array
	const published = input === '' ? [] : [JSON.parse(input)].flat();
	console.log(nextVersion(process.argv[2], published));
}
