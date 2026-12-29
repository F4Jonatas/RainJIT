/**
 * Comments on the issues to tell each submitter what happened.
 *
 * Reads the list written by `catalog.mjs`: `{ issue, body, once }`. A notice
 * with `once` is posted a single time on an issue.
 *
 * Environment:
 * - `GITHUB_REPOSITORY`: `owner/name`
 * - `GITHUB_TOKEN`: token that can write on the issues
 * - `NOTICES_FILE`: list of comments to post
 *
 * @file notify.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

import { readFile } from 'node:fs/promises';

const repository = process.env.GITHUB_REPOSITORY;
const headers = {
	Authorization: `Bearer ${process.env.GITHUB_TOKEN}`,
	'User-Agent': 'catalog-builder',
};

let failures = 0;

for (const { issue, body, once } of JSON.parse(await readFile(process.env.NOTICES_FILE, 'utf8'))) {
	const address = `https://api.github.com/repos/${repository}/issues/${issue}/comments`;
	const marker = once ? `<!-- catalog:${once} -->` : '';

	try {
		if (marker) {
			const response = await fetch(`${address}?per_page=100`, { headers });

			if (!response.ok)
				throw new Error(`HTTP ${response.status}`);

			if ((await response.json()).some((comment) => comment.body.includes(marker)))
				continue;
		}

		const response = await fetch(address, {
			method: 'POST',
			headers,
			body: JSON.stringify({ body: marker ? `${body}\n\n${marker}` : body }),
		});

		if (!response.ok)
			throw new Error(`HTTP ${response.status}`);
	}
	catch (error) {
		failures++;
		console.log(`::warning::issue #${issue}: comment not posted (${error.message})`);
	}
}

if (failures)
	process.exitCode = 1;
