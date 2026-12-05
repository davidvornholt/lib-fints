// Turns upstream's package into the fork package's, in the working tree only:
// the manifest names the fork, every source file the fork added or changed says
// so with its date, and the README opens with a notice. LGPL-2.1 asks this of a
// modified version (section 2a) and of the source it ships (section 6).
// Usage: node package-manifest.cjs <name> <version> <upstream release tag>
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');

const [name, version, releaseTag] = process.argv.slice(2);
const git = (...args) => execFileSync('git', args, { encoding: 'utf8' }).trim();
const upstreamVersion = releaseTag.replace(/^v/, '');

const manifest = JSON.parse(fs.readFileSync('package.json', 'utf8'));
manifest.name = name;
manifest.version = version;
manifest.description = `Fork of lib-fints with SEPA credit transfers ahead of its release. ${manifest.description}`;
manifest.repository = { type: 'git', url: 'git+https://github.com/davidvornholt/lib-fints.git' };
manifest.homepage = 'https://github.com/davidvornholt/lib-fints/blob/dv/FORK.md';
manifest.bugs = { url: 'https://github.com/davidvornholt/lib-fints/issues' };
// The release job publishes to npm's registry and nowhere else
delete manifest.publishConfig;
// The source and everything its build needs, so that the package can be rebuilt from it
manifest.files = [
	...new Set([
		...(manifest.files ?? []),
		'./src',
		'FORK.md',
		'tsconfig.json',
		'biome.json',
		'pnpm-workspace.yaml',
	]),
];
// The fork build tells from this which commit the published version was built from
manifest.gitHead = git('rev-parse', 'HEAD');
fs.writeFileSync('package.json', `${JSON.stringify(manifest, null, '\t')}\n`);

// The package has no .gitignore for Biome to read, and needs none: Biome skips
// dist through its own configuration and node_modules always
const biome = fs.readFileSync('biome.json', 'utf8');
const vcsEnabled = /("vcs":\s*\{[^}]*"enabled":\s*)true/;
if (!vcsEnabled.test(biome)) {
	throw new Error('biome.json no longer enables vcs as this script expects');
}
fs.writeFileSync('biome.json', biome.replace(vcsEnabled, '$1false'));

const changes = git('diff', '--name-status', '--no-renames', releaseTag, 'HEAD', '--', 'src')
	.split('\n')
	.filter(Boolean)
	.map((line) => line.split('\t'))
	.filter(([status, file]) => status !== 'D' && file.endsWith('.ts'));
for (const [status, file] of changes) {
	const date = git('log', '-1', '--format=%cs', `${releaseTag}..HEAD`, '--', file);
	const what = status === 'A' ? 'Added to' : 'Changed from';
	const notice = `// ${what} lib-fints ${upstreamVersion} for ${name}, last on ${date}. FORK.md lists the changes.\n`;
	fs.writeFileSync(file, notice + fs.readFileSync(file, 'utf8'));
}

const readmeNotice = `> **This is a modified version of [lib-fints](https://github.com/robocode13/lib-fints) ${upstreamVersion} by Robert Weber**, published as \`${name}\` from [davidvornholt/lib-fints](https://github.com/davidvornholt/lib-fints/tree/dv). It adds what upstream hasn't released yet; [FORK.md](https://github.com/davidvornholt/lib-fints/blob/dv/FORK.md) lists the changes, and each source file the fork added or changed says so in its first line. It is licensed under the LGPL-2.1-or-later like the original, and its source is in \`src\`.\n\n`;
fs.writeFileSync('README.md', readmeNotice + fs.readFileSync('README.md', 'utf8'));
