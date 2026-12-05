// Turns upstream's package manifest and README into the fork package's, in the
// working tree only. Usage: node package-manifest.cjs <name> <version>
const fs = require('node:fs');

const [name, version] = process.argv.slice(2);
const manifest = JSON.parse(fs.readFileSync('package.json', 'utf8'));

manifest.name = name;
manifest.version = version;
manifest.description = `Fork of lib-fints with SEPA credit transfers ahead of its release. ${manifest.description}`;
manifest.repository = { type: 'git', url: 'git+https://github.com/davidvornholt/lib-fints.git' };
manifest.homepage = 'https://github.com/davidvornholt/lib-fints/blob/dv/FORK.md';
manifest.bugs = { url: 'https://github.com/davidvornholt/lib-fints/issues' };
manifest.files = [...new Set([...(manifest.files ?? []), './src', 'FORK.md'])];
fs.writeFileSync('package.json', `${JSON.stringify(manifest, null, '\t')}\n`);

const notice = `> **This is a modified version of [lib-fints](https://github.com/robocode13/lib-fints) by Robert Weber**, published as \`${name}\` from [davidvornholt/lib-fints](https://github.com/davidvornholt/lib-fints/tree/dv). It adds what upstream hasn't released yet; [FORK.md](https://github.com/davidvornholt/lib-fints/blob/dv/FORK.md) lists the changes. It is licensed under the LGPL-2.1-or-later like the original, and its source is in \`src\`.\n\n`;
fs.writeFileSync('README.md', notice + fs.readFileSync('README.md', 'utf8'));
