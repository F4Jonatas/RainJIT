/**
 * Builds `catalog.json` and keeps a copy of the downloadable files.
 *
 * Every issue with the `submit` label, open or closed, and without the `report`
 * label, becomes one item after the antivirus. The body of the issue is the one
 * written by the form `.github/ISSUE_TEMPLATE/submit.yml`. The result is
 * written into the checkout of the `catalog` branch, and the workflow publishes
 * it.
 *
 * The labels keep the state: a submission without the label of a scan, or
 * changed after it, is pending. What cannot be scanned now stays pending.
 *
 * The flagged files are listed in `virus-check.json`, each with the address of
 * its report on VirusTotal. The owner of the repository releases them by
 * removing the label `virus-suspect`.
 *
 * Each item may have copies in `files/<id>/`: the scanned resource and, in
 * `preview/`, its images. For links to GitHub, the license and the owner of the
 * repository are read again on every run.
 *
 * In an item, `sourceURL` is the address of the resource, `link` the page where
 * it was obtained (or its repository on GitHub) and `size` the bytes of its
 * copy.
 *
 * Environment:
 * - `GITHUB_REPOSITORY`: `owner/name`
 * - `GITHUB_TOKEN`: token that can read and label the issues
 * - `VIRUSTOTAL_API_KEY`: key used by `scan.mjs`
 * - `CATALOG_DIR`: folder with the checkout of the `catalog` branch
 * - `NOTICES_FILE`: where the comments for the submitters are written
 * - `CHECK_ONLY`: only tells, in `GITHUB_OUTPUT`, whether there is something
 *   to scan
 *
 * @file catalog.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

import { execFile } from 'node:child_process';
import { access, appendFile, mkdir, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { isIP } from 'node:net';
import { join } from 'node:path';

import { findBlocked, Pending, REMOVED_TEXT, REMOVED_TITLE, scanFile, scanImage, scanUrl } from './scan.mjs';

const SCHEMA_VERSION = 1;
// Raised when the rules of the scan change, so every item is scanned again.
const SCAN_VERSION = 2;
const MAX_IMAGES = 5;
const MAX_LINKS = 10;
const LINK = /(?:https?:\/\/|\bwww\.)[^\s<>"'`()[\]]+/gi;
const SUBMIT_LABEL = 'submit';
const REPORT_LABEL = 'report';
const SCANNED = 'virus-scanned';
const SUSPECT = 'virus-suspect';
const SKIPPED = 'not-scanned';
const SCAN_LABELS = [SCANNED, SUSPECT, SKIPPED];
// Ends the notice of the bot with the sha256 of the files that may be released.
const FILES_MARK = /<!-- catalog:files ([0-9a-f,]+) -->\s*$/;
// So a run ends in time; the rest waits for the next one.
const MAX_SCANS_PER_RUN = 10;
const BRANCH = 'catalog';
const MAX_FILE_BYTES = 50 * 1024 * 1024;
const DOWNLOAD_TIMEOUT_MS = 120000;
const FILE_EXTENSION = /\.(rmskin|zip|7z|rar|dll|lua)$/i;
const OPTIMIZE_TIMEOUT_MS = 120000;
// Both work without loss. GIF and WebP stay as they are.
const OPTIMIZERS = {
	png: ['optipng', '-quiet', '-strip', 'all'],
	bmp: ['optipng', '-quiet', '-strip', 'all'],
	jpg: ['jpegoptim', '--quiet', '--strip-all'],
};

// Titles of the form fields, in the order of `submit.yml`. The optional ones are
// not in every issue: forms changed over time.
const FIELDS = [
	['name', 'Resource Name', true],
	['type', 'Resource Type'],
	['link', 'Resource Link'],
	['page', 'Project Page (optional)', true],
	['description', 'Description'],
	['preview', 'Preview / Screenshot (optional)'],
	['dependencies', 'Dependencies'],
	['rainmeter', 'Rainmeter Version', true],
	['authors', 'Copyright'],
	['license', 'License'],
];

const RAINMETER_VERSIONS = {
	'4.5 or newer': '4.5+',
	'5.0 or newer': '5.0+',
	'4.5 only': '4.5',
};

const TYPES = {
	'Module (.dll)': 'dll',
	'Module (.lua)': 'lua',
	'Skin (.rmskin)': 'rmskin',
	'Archive (.zip)': 'zip',
};

const repository = process.env.GITHUB_REPOSITORY;
const token = process.env.GITHUB_TOKEN;
const catalogDir = process.env.CATALOG_DIR;
const noticesFile = process.env.NOTICES_FILE;

// What could not be copied, by issue number, to tell the submitter.
const problems = new Map();


/**
 * Throws on any API error, so a failure never empties the catalog.
 *
 * @param {string} query - GraphQL query.
 * @param {object} variables
 * @returns {Promise<object>} Data of the answer.
 */
async function graphql(query, variables) {
	const response = await fetch('https://api.github.com/graphql', {
		method: 'POST',
		headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'catalog-builder' },
		body: JSON.stringify({ query, variables }),
	});
	const result = await response.json();

	if (!response.ok || result.errors)
		throw new Error(`GitHub API: ${JSON.stringify(result.errors ?? result)}`);

	return result.data;
}


/**
 * @param {string} label
 * @returns {Promise<object[]>} Issues with the label, open or closed.
 */
async function fetchIssues(label) {
	const [owner, name] = repository.split('/');
	const query = `
		query($owner: String!, $name: String!, $labels: [String!], $cursor: String) {
			repository(owner: $owner, name: $name) {
				issues(first: 100, after: $cursor, states: [OPEN, CLOSED], labels: $labels) {
					pageInfo { hasNextPage endCursor }
					nodes {
						number url title body createdAt
						author { login }
						labels(first: 50) { nodes { name } }
						userContentEdits(first: 100) { nodes { editedAt editor { login } } }
						timelineItems(last: 30, itemTypes: [LABELED_EVENT]) {
							nodes { ... on LabeledEvent { createdAt label { name } actor { login } } }
						}
						unlabeled: timelineItems(last: 100, itemTypes: [UNLABELED_EVENT]) {
							nodes { ... on UnlabeledEvent { createdAt label { name } actor { login } } }
						}
						comments(last: 100) { nodes { createdAt body author { login } } }
					}
				}
			}
		}`;

	const issues = [];
	let cursor = null;

	do {
		const data = await graphql(query, { owner, name, labels: [label], cursor });
		const page = data.repository.issues;
		issues.push(...page.nodes);
		cursor = page.pageInfo.hasNextPage ? page.pageInfo.endCursor : null;
	} while (cursor);

	return issues.sort((a, b) => a.number - b.number);
}


/**
 * Splits the body of a form issue into its fields.
 *
 * A title is only accepted in the order of the form, so a `###` heading typed
 * by the submitter inside a field does not start another one.
 *
 * @param {string} body - Body of the issue.
 * @returns {Record<string, string>} Text of each field, empty when not answered.
 */
function parseForm(body) {
	// What `preview.mjs` adds at the end is not part of the form.
	const mark = body?.lastIndexOf('<!-- catalog:report -->') ?? -1;
	const form = mark < 0 ? body ?? '' : body.slice(0, mark);
	const lines = form.replace(/\r\n?/g, '\n').split('\n');
	const content = {};
	let next = 0;
	let current = null;

	const isTitle = (line, index) => index < FIELDS.length && line.trimEnd() === `### ${FIELDS[index][1]}`;

	for (const line of lines) {
		const position = FIELDS[next]?.[2] && isTitle(line, next + 1) ? next + 1 : next;

		if (isTitle(line, position)) {
			current = FIELDS[position][0];
			content[current] = [];
			next = position + 1;
		}
		else if (current) {
			content[current].push(line);
		}
	}

	return Object.fromEntries(FIELDS.map(([key]) => {
		const text = (content[key] ?? []).join('\n').trim();
		return [key, text === '_No response_' ? '' : text];
	}));
}


/**
 * @param {string} markdown - Text of a field.
 * @returns {string} The same text without Markdown and HTML.
 */
function plainText(markdown) {
	return markdown
		.replace(/<!--[\s\S]*?-->/g, '')
		.replace(/<(https?:\/\/[^>\s]+)>/g, '$1')
		.replace(/!\[[^\]]*\]\([^)]*\)/g, '')
		.replace(/\[([^\]]*)\]\(([^)\s]*)[^)]*\)/g, '$1 ($2)')
		.replace(/<\/?[a-z][^>]*>/gi, '')
		.replace(/^[ \t]*(?:#{1,6}[ \t]|>)[ \t]*/gm, '')
		.replace(/\*\*|~~|`+/g, '')
		.replace(/\n{3,}/g, '\n\n')
		.trim();
}


/**
 * A new malicious link is unknown to VirusTotal, so none is published: the
 * resource has its own field.
 *
 * @param {string} markdown - Text of a field.
 * @returns {string} Its plain text, without links.
 */
function withoutLinks(markdown) {
	return plainText(markdown)
		.replace(/\s*\((?:https?:\/\/|www\.)[^)\s]*\)/gi, '')
		.replace(LINK, '')
		.replace(/[ \t]{2,}/g, ' ')
		.replace(/[ \t]+$/gm, '')
		.trim();
}


/**
 * @param {string} text - Value of the link field.
 * @returns {URL|null} The first web address of the text.
 */
function toUrl(text) {
	const match = text.match(/https?:\/\/[^\s<>"']+/);

	try {
		return match ? new URL(match[0]) : null;
	}
	catch {
		return null;
	}
}


/**
 * @param {URL} url
 * @returns {string} Name of the site that holds the address.
 */
function sourceOf(url) {
	const host = url.hostname;
	const isFrom = (domain) => host === domain || host.endsWith(`.${domain}`);

	if (host === 'forum.rainmeter.net') return 'forum';
	if (isFrom('deviantart.com')) return 'deviantart';
	if (isFrom('github.com') || isFrom('githubusercontent.com')) return 'github';
	if (isFrom('discord.com') || isFrom('discordapp.com') || isFrom('discordapp.net')) return 'discord';

	return 'other';
}


/**
 * Only public HTTPS names are downloaded: the address comes from anyone and the
 * content is published.
 *
 * @param {URL} url
 * @returns {boolean}
 */
function isSafe(url) {
	const host = url.hostname.replace(/^\[|\]$/g, '');
	return url.protocol === 'https:' && !isIP(host) && host.includes('.');
}


/**
 * @param {Response} response
 * @param {URL} url - Address sent by the submitter.
 * @returns {string} A name that is safe to use on disk.
 */
function fileName(response, url) {
	const disposition = response.headers.get('content-disposition') ?? '';
	const encoded = disposition.match(/filename\*=UTF-8''([^;]+)/i)?.[1];
	const quoted = disposition.match(/filename="?([^";]+)"?/i)?.[1];
	let name = encoded ?? quoted ?? url.pathname.split('/').pop();

	try {
		name = decodeURIComponent(name);
	}
	catch {
		// A lone `%` is kept as it is.
	}

	return name.replace(/[^\p{L}\p{N}._ ()-]/gu, '_').replace(/^\.+/, '').slice(-120);
}


/**
 * @param {URL} url
 * @returns {Promise<Response>} Successful answer of a public address.
 */
async function request(url) {
	const response = await fetch(url, {
		headers: { 'User-Agent': 'catalog-builder' },
		signal: AbortSignal.timeout(DOWNLOAD_TIMEOUT_MS),
	});

	if (!response.ok)
		throw new Error(`HTTP ${response.status}`);

	if (!isSafe(new URL(response.url)))
		throw new Error('redirected to a blocked address');

	return response;
}


class TooLarge extends Error {}


/**
 * @param {Response} response
 * @returns {Promise<Buffer>} Body of the answer, up to the size limit.
 */
async function readBody(response) {
	const chunks = [];
	let size = 0;

	for await (const chunk of response.body) {
		size += chunk.length;

		if (size > MAX_FILE_BYTES)
			throw new TooLarge('file larger than the limit');

		chunks.push(chunk);
	}

	return Buffer.concat(chunks);
}


/**
 * @param {URL} url
 * @returns {Promise<{name: string, data: Buffer}|null>} `null` when the address
 *   answers with something that is not a file, such as a page.
 */
async function download(url) {
	const response = await request(url);

	if ((response.headers.get('content-type') ?? '').startsWith('text/html'))
		return null;

	return { name: fileName(response, url) || 'file', data: await readBody(response) };
}


/**
 * @param {number} id - Number of the issue.
 * @param {...string} parts - Path inside the folder of the item.
 * @returns {string} Public address of a copy kept by the catalog.
 */
function copyAddress(id, ...parts) {
	const path = parts.map(encodeURIComponent).join('/');
	return `https://raw.githubusercontent.com/${repository}/${BRANCH}/files/${id}/${path}`;
}


/**
 * @param {string} message - Text written to the log of the workflow.
 */
function warn(message) {
	console.log(`::warning::${message.replace(/\s+/g, ' ')}`);
}


/**
 * @param {string} path
 * @returns {Promise<boolean>}
 */
function exists(path) {
	return access(path).then(() => true, () => false);
}


/**
 * @param {number} id - Number of the issue.
 * @param {string} problem - Sentence shown to the submitter.
 */
function addProblem(id, problem) {
	warn(`issue #${id}: ${problem}`);
	problems.set(id, [...(problems.get(id) ?? []), problem]);
}


/**
 * Keeps the published result of the scan while the submission is the same.
 *
 * @param {object} item - Item of the catalog, filled when the answer is `true`.
 * @param {object|undefined} previous - Same item in the published catalog.
 * @returns {Promise<boolean>} Whether there is no need to scan it again.
 */
async function reuse(item, previous) {
	// A catalog published before `sourceURL` has that address in `link`.
	if (previous?.scan?.version !== SCAN_VERSION || (previous.sourceURL ?? previous.link) !== item.sourceURL
		|| previous.updatedAt !== item.updatedAt)
		return false;

	const prefix = copyAddress(item.id, '');

	for (const address of [previous.download, ...previous.preview]) {
		if (address && !await exists(join(catalogDir, 'files', String(item.id), ...address.slice(prefix.length).split('/').map(decodeURIComponent))))
			return false;
	}

	item.preview = previous.preview;
	item.directDownload = previous.directDownload;
	item.download = previous.download;
	item.scan = previous.scan;
	return true;
}


/**
 * Downloads and checks the preview images. One that cannot be read is left out:
 * the original address is never published.
 *
 * @param {string[]} addresses
 * @returns {Promise<{images: {name: string, data: Buffer}[], problems: string[],
 *   threat: string|null}>}
 */
async function readImages(addresses) {
	const answer = { images: [], problems: [], threat: null };

	for (const [index, address] of addresses.slice(0, MAX_IMAGES).entries()) {
		let data;

		try {
			const url = new URL(address);

			if (!isSafe(url))
				throw new Error('blocked address');

			const link = await scanUrl(url.href);

			if (link)
				return { ...answer, threat: `image ${index + 1}: ${link}` };

			data = await readBody(await request(url));
		}
		catch (error) {
			if (error instanceof Pending)
				throw error;

			answer.problems.push(`Image ${index + 1} was not copied: ${error.message}. Edit the issue to try again.`);
			continue;
		}

		const { extension, threat } = await scanImage(data);

		if (threat)
			return { ...answer, threat: `image ${index + 1}: ${threat}` };

		if (extension)
			answer.images.push({ name: `${index + 1}.${extension}`, data });
		else
			answer.problems.push(`Image ${index + 1} was not copied: it is not an image.`);
	}

	return answer;
}


/**
 * @param {object} submission - `url` and `links` of the fields, and the
 *   addresses of the `images`.
 * @param {Set<string>} released - sha256 of the files the maintainer released.
 * @returns {Promise<object>} `result`, one of the scan labels, with what was
 *   read from the file and the images. `flagged` is `null` when the file was
 *   not reached.
 */
async function examine({ url, links, images }, released) {
	const answer = {
		result: SKIPPED, sha256: null, executables: [], commands: [], threats: [], flagged: [],
		images: [], problems: [], file: null, direct: false,
	};
	const suspect = (threat) => ({ ...answer, result: SUSPECT, threats: [threat], flagged: null });

	if (links.length > MAX_LINKS)
		return suspect('the text has too many links');

	const link = await scanUrl(url.href);

	if (link)
		return suspect(link);

	for (const address of links) {
		const found = await scanUrl(address.startsWith('www.') ? `http://${address}` : address);

		if (found)
			return suspect(`a link of the text: ${found}`);
	}

	const preview = await readImages(images);

	if (preview.threat)
		return suspect(preview.threat);

	answer.images = preview.images;
	answer.problems = preview.problems;

	if (!isSafe(url))
		return answer;

	let file;

	try {
		file = await download(url);
	}
	catch (error) {
		if (error instanceof TooLarge)
			return { ...answer, direct: true };

		throw error;
	}

	if (!file)
		return answer;

	const found = await scanFile(file.name, file.data, released);

	return { ...answer, ...found, result: found.threats.length ? SUSPECT : SCANNED, file, direct: true };
}


/**
 * Writes the scanned file as the copy of the item. The `preview` folder stays.
 *
 * @param {object} item - Item of the catalog, changed in place.
 * @param {{name: string, data: Buffer}|null} file
 */
async function saveCopy(item, file) {
	const folder = join(catalogDir, 'files', String(item.id));

	for (const entry of await readdir(folder, { withFileTypes: true }).catch(() => [])) {
		if (entry.isFile())
			await rm(join(folder, entry.name), { force: true });
	}

	if (!file || !FILE_EXTENSION.test(file.name))
		return;

	await mkdir(folder, { recursive: true });
	await writeFile(join(folder, file.name), file.data);
	item.download = copyAddress(item.id, file.name);
}


/**
 * Puts the label of a scan on an issue. An old one is removed first, so the date
 * of the label is the date of this scan.
 *
 * @param {object} issue - Issue returned by the API.
 * @param {string} label
 */
async function setScanLabel(issue, label) {
	const address = `https://api.github.com/repos/${repository}/issues/${issue.number}/labels`;
	const headers = { Authorization: `Bearer ${token}`, 'User-Agent': 'catalog-builder' };

	for (const { name } of issue.labels.nodes) {
		if (!SCAN_LABELS.includes(name))
			continue;

		const response = await fetch(`${address}/${encodeURIComponent(name)}`, { method: 'DELETE', headers });

		if (!response.ok && response.status !== 404)
			throw new Error(`label not removed: HTTP ${response.status}`);
	}

	const response = await fetch(address, { method: 'POST', headers, body: JSON.stringify({ labels: [label] }) });

	if (!response.ok)
		throw new Error(`label not added: HTTP ${response.status}`);
}


/**
 * Makes the copy of an image smaller. On any failure it stays as it was.
 *
 * @param {string} folder
 * @param {{name: string, data: Buffer}} image - Already written in the folder.
 * @returns {Promise<string>} Name of the copy: a `.bmp` becomes a `.png`.
 */
async function optimize(folder, { name, data }) {
	const extension = name.slice(name.lastIndexOf('.') + 1);

	// Stripping the extra chunks of an animated PNG could stop the animation.
	if (!OPTIMIZERS[extension] || data.includes('acTL'))
		return name;

	const [command, ...options] = OPTIMIZERS[extension];
	// The tool reads a file sent by anyone, so it does not get the keys.
	const settings = { env: { PATH: process.env.PATH }, timeout: OPTIMIZE_TIMEOUT_MS };
	const failure = await new Promise((resolve) => execFile(command, [...options, join(folder, name)], settings, resolve));

	if (failure) {
		warn(`image not optimized: ${failure.message}`);
		return name;
	}

	if (extension !== 'bmp')
		return name;

	await rm(join(folder, name), { force: true });
	return name.replace(/bmp$/, 'png');
}


/**
 * Writes the checked images as the `preview` of the item, optimized.
 *
 * @param {object} item - Item of the catalog, changed in place.
 * @param {{name: string, data: Buffer}[]} images
 */
async function saveImages(item, images) {
	const folder = join(catalogDir, 'files', String(item.id), 'preview');

	await rm(folder, { recursive: true, force: true });

	for (const image of images) {
		await mkdir(folder, { recursive: true });
		await writeFile(join(folder, image.name), image.data);
		item.preview.push(copyAddress(item.id, 'preview', await optimize(folder, image)));
	}
}


/**
 * @param {URL} url
 * @returns {string|null} `owner/name` of the GitHub repository of an address.
 */
function repositoryOf(url) {
	if (url.hostname !== 'github.com' && url.hostname !== 'raw.githubusercontent.com')
		return null;

	const [owner, name] = url.pathname.split('/').filter(Boolean);

	// Files attached to issues do not belong to a repository.
	if (!name || owner === 'user-attachments')
		return null;

	return `${owner}/${name.replace(/\.git$/, '')}`;
}


/**
 * Fills `repositoryOwner` and `license` with what GitHub knows about the
 * repository. The license of the form is kept when GitHub does not find one.
 *
 * @param {object} item - Item of the catalog, changed in place.
 * @param {URL} url - Address of the item.
 * @param {object|undefined} previous - Same item in the published catalog.
 */
async function readRepository(item, url, previous) {
	const path = repositoryOf(url);

	if (!path)
		return;

	try {
		const response = await fetch(`https://api.github.com/repos/${path}`, {
			headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'catalog-builder' },
		});

		if (response.status === 404)
			return;

		if (!response.ok)
			throw new Error(`HTTP ${response.status}`);

		const data = await response.json();
		const license = data.license?.spdx_id;

		item.repositoryOwner = data.owner.login;

		if (license && license !== 'NOASSERTION')
			item.license = license;
	}
	catch (error) {
		warn(`issue #${item.id}: repository not read (${error.message})`);

		// A temporary failure keeps what was published before.
		if ((previous?.sourceURL ?? previous?.link) === item.sourceURL) {
			item.repositoryOwner = previous.repositoryOwner ?? null;
			item.license = previous.license;
		}
	}
}


/**
 * Edits made by a workflow, such as the images of `preview.mjs`, do not count:
 * the submission did not change.
 *
 * @param {object} issue - Issue returned by the API.
 * @returns {string} When the submitter last changed the text.
 */
function lastChange(issue) {
	const dates = issue.userContentEdits.nodes
		.filter((edit) => !edit.editor?.login.startsWith('github-actions'))
		.map((edit) => edit.editedAt);

	return [issue.createdAt, ...dates].sort().at(-1);
}


/**
 * @param {object} issue - Issue returned by the API.
 * @param {string} name
 * @returns {object|undefined} Last time the label was added.
 */
function lastLabel(issue, name) {
	return issue.timelineItems.nodes.findLast((event) => event.label.name === name);
}


function hasLabel(issue, name) {
	return issue.labels.nodes.some((label) => label.name === name);
}


/**
 * When the owner of the repository removes `virus-suspect`, the files of the
 * last notice of the bot before that are released.
 *
 * @param {object} issue - Issue returned by the API.
 * @returns {Set<string>} sha256 of the released files.
 */
function releasedFiles(issue) {
	const owner = repository.split('/')[0];
	const lists = issue.comments.nodes
		.filter((comment) => comment.author?.login === 'github-actions' && FILES_MARK.test(comment.body));
	const released = new Set();

	for (const event of issue.unlabeled.nodes) {
		if (event.label.name !== SUSPECT || event.actor?.login !== owner)
			continue;

		const list = lists.findLast((comment) => comment.createdAt <= event.createdAt);

		for (const sha256 of list?.body.match(FILES_MARK)[1].split(',') ?? [])
			released.add(sha256);
	}

	return released;
}


/**
 * @param {object} issue - Issue returned by the API.
 * @returns {object|null} The `item`, without files yet, and what has to be
 *   checked; `null` without a name and a link.
 */
function toItem(issue) {
	const form = parseForm(issue.body);
	const url = toUrl(form.link);
	// The name is the title of the issue; older ones have it in a field.
	const name = withoutLinks(form.name || issue.title.replace(/^\s*\[Submit\]:?/i, ''));

	if (!name || !url)
		return null;

	const dependencies = [...form.dependencies.matchAll(/^- \[[xX]\] (.+)$/gm)]
		.map((match) => match[1].trim())
		.filter((dependency) => !dependency.startsWith('None'));
	const page = toUrl(form.page);
	const project = repositoryOf(url);

	const item = {
		id: issue.number,
		name,
		type: TYPES[form.type] ?? 'other',
		description: withoutLinks(form.description),
		preview: [],
		authors: form.authors.split(';').map(withoutLinks).filter(Boolean),
		repositoryOwner: null,
		license: form.license,
		dependencies,
		rainmeterVersion: RAINMETER_VERSIONS[form.rainmeter] ?? null,
		link: page && isSafe(page) ? page.href : project && `https://github.com/${project}`,
		sourceURL: url.href,
		source: sourceOf(url),
		directDownload: false,
		download: null,
		size: null,
		submittedBy: issue.author?.login ?? 'ghost',
		issue: issue.url,
		createdAt: issue.createdAt,
		updatedAt: lastChange(issue),
	};

	// The links of these fields, the project page included, go to VirusTotal.
	const text = [name, form.description, form.authors, form.page].join('\n');
	const links = [...new Set(text.match(LINK) ?? [])];
	const images = [...new Set(form.preview.match(/https?:\/\/[^\s<>"'()[\]]+/g) ?? [])];

	return { item, url, links, images };
}


/**
 * The notice of an item that left the catalog with the `report` label.
 *
 * The reporter and the reason come from the report form, only when the label was
 * added by a workflow. A label added by hand has no reason.
 *
 * @param {object} issue - The reported submission.
 * @param {object[]} reports - Issues with the `report` label.
 * @returns {string} Text of the comment.
 */
function removalNotice(issue, reports) {
	const text = 'Your submission was removed from the catalog after a report.';
	const report = reports.findLast((entry) => !hasLabel(entry, SUBMIT_LABEL)
		&& Number(entry.body.match(/^### Item Number\s+#?(\d+)\s*$/m)?.[1]) === issue.number);

	if (!report || !lastLabel(issue, REPORT_LABEL)?.actor?.login.startsWith('github-actions'))
		return text;

	// `preview.mjs` may not have replaced the text yet.
	const removed = findBlocked(report.body) || report.body.includes(REMOVED_TEXT);
	const written = (report.body.split(/^### Reason\s*$/m)[1] ?? '').replaceAll('`', "'").trim().slice(0, 1000);

	// Inside a code block the reason cannot mention anyone or change the layout.
	const reason = removed ? REMOVED_TEXT : `\`\`\`text\n${written}\n\`\`\``;

	return `${text}\n\nReported by @${report.author?.login ?? 'ghost'}. Reason:\n\n${reason}`;
}


const catalogFile = join(catalogDir, 'catalog.json');
const published = await readFile(catalogFile, 'utf8').then(JSON.parse, () => ({ items: [] }));
const previousItems = new Map(published.items.map((item) => [item.id, item]));
const items = [];
const notices = [];
const reported = [];
const ready = [];
const pending = [];
const checkFile = join(catalogDir, 'virus-check.json');
const previousCheck = await readFile(checkFile, 'utf8').then(JSON.parse, () => ({ files: [] }));
// Flagged files by issue number.
const flagged = new Map();
const submissions = new Set();

for (const entry of previousCheck.files)
	flagged.set(entry.item, [...(flagged.get(entry.item) ?? []), entry]);

for (const issue of await fetchIssues(SUBMIT_LABEL)) {
	if (hasLabel(issue, REPORT_LABEL)) {
		if (previousItems.has(issue.number))
			reported.push(issue);

		continue;
	}

	submissions.add(issue.number);

	// The command may still be there, or `preview.mjs` has already replaced it.
	if (findBlocked(`${issue.title}\n${issue.body}`) || issue.title === REMOVED_TITLE
		|| issue.body.includes(REMOVED_TEXT)) {
		if (!process.env.CHECK_ONLY && !hasLabel(issue, SUSPECT)) {
			await setScanLabel(issue, SUSPECT);
			notices.push({
				issue: issue.number,
				body: 'The antivirus flagged your submission, so it is not in the catalog.\n\n- the text has a blocked command',
			});
		}

		continue;
	}

	const result = toItem(issue);

	if (!result) {
		console.log(`::warning::issue #${issue.number}: ignored, it has no name or no link`);
		notices.push({
			issue: issue.number,
			body: 'Your submission is not in the catalog: the name or the link is missing.',
			once: 'ignored',
		});
		continue;
	}

	// A suspect one is only looked at again when the submitter changes it.
	if (hasLabel(issue, SUSPECT) && lastLabel(issue, SUSPECT)?.createdAt >= result.item.updatedAt)
		continue;

	const entry = { issue, ...result, previous: previousItems.get(issue.number) };

	if ((hasLabel(issue, SCANNED) || hasLabel(issue, SKIPPED)) && await reuse(entry.item, entry.previous))
		ready.push(entry);
	else
		pending.push(entry);
}

if (process.env.CHECK_ONLY) {
	console.log(`${pending.length} submission(s) to scan`);
	await appendFile(process.env.GITHUB_OUTPUT, `pending=${pending.length > 0}\n`);
	process.exit();
}

if (pending.length && !process.env.VIRUSTOTAL_API_KEY)
	throw new Error('VIRUSTOTAL_API_KEY is missing');

for (const { item, url, previous } of ready) {
	await readRepository(item, url, previous);
	items.push(item);
}

// Items scanned on this run, and those with released files.
const scanned = new Set();
const releases = new Set();

for (const entry of pending.slice(0, MAX_SCANS_PER_RUN)) {
	const { issue, item, url, previous } = entry;

	try {
		const answer = await examine(entry, releasedFiles(issue));

		await setScanLabel(issue, answer.result);

		if (answer.flagged) {
			flagged.set(item.id, answer.flagged.map((file) => ({ item: item.id, issue: issue.url, ...file })));

			if (answer.flagged.some((file) => file.released))
				releases.add(item.id);
		}

		if (answer.result === SUSPECT) {
			const threats = answer.threats.map((threat) => `- ${threat}`).join('\n');
			const open = (answer.flagged ?? []).filter((file) => !file.released).map((file) => file.sha256);
			const release = open.length
				? `\n\nThe maintainer may release a file after checking it.\n\n<!-- catalog:files ${open.join(',')} -->`
				: '';

			notices.push({
				issue: item.id,
				body: `The antivirus flagged your submission, so it is not in the catalog.\n\n${threats}${release}`,
			});
			continue;
		}

		item.directDownload = answer.direct;
		item.scan = {
			version: SCAN_VERSION,
			result: answer.result,
			sha256: answer.sha256,
			executables: answer.executables,
			commands: answer.commands,
		};
		await readRepository(item, url, previous);
		await saveCopy(item, answer.file);
		await saveImages(item, answer.images);
		answer.problems.forEach((problem) => addProblem(item.id, problem));
		scanned.add(item.id);
		items.push(item);
	}
	catch (error) {
		warn(`issue #${item.id}: not scanned (${error.message})`);

		if (error.quota)
			break;

		if (!(error instanceof Pending)) {
			notices.push({
				issue: item.id,
				body: 'Your submission is not in the catalog yet: it could not be checked. It will be tried again.',
				once: 'unchecked',
			});
		}
	}
}

// Read from the copy, so items scanned before have a size too.
for (const item of items) {
	if (item.download) {
		const name = decodeURIComponent(item.download.slice(copyAddress(item.id, '').length));
		item.size = (await stat(join(catalogDir, 'files', String(item.id), name))).size;
	}
}

items.sort((a, b) => a.id - b.id);

// Copies of items that left the catalog.
const filesDir = join(catalogDir, 'files');
const kept = new Set(items.map((item) => String(item.id)));

for (const folder of await readdir(filesDir).catch(() => [])) {
	if (!kept.has(folder))
		await rm(join(filesDir, folder), { recursive: true, force: true });
}

const unchanged = published.updatedAt && JSON.stringify(published.items) === JSON.stringify(items);
const catalog = {
	schemaVersion: SCHEMA_VERSION,
	updatedAt: unchanged ? published.updatedAt : new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
	items,
};

await writeFile(catalogFile, `${JSON.stringify(catalog, null, '\t')}\n`);
console.log(`${items.length} item(s) in the catalog`);

// Reported and deleted submissions leave this list too.
const files = [...flagged]
	.filter(([id]) => submissions.has(id))
	.sort(([a], [b]) => a - b)
	.flatMap(([, entries]) => entries)
	// Added here, so the entries of earlier runs have it too.
	.map((entry) => ({ ...entry, report: `https://www.virustotal.com/gui/file/${entry.sha256}` }));
const sameFiles = previousCheck.updatedAt && JSON.stringify(previousCheck.files) === JSON.stringify(files);
const check = {
	schemaVersion: SCHEMA_VERSION,
	updatedAt: sameFiles ? previousCheck.updatedAt : new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
	files,
};

await writeFile(checkFile, `${JSON.stringify(check, null, '\t')}\n`);

for (const item of items) {
	const previous = previousItems.get(item.id);

	if (!scanned.has(item.id) && JSON.stringify(previous) === JSON.stringify(item))
		continue;

	let text = previous ? 'Your submission was updated in the catalog.' : 'Your submission is now in the catalog.';

	if (scanned.has(item.id)) {
		if (releases.has(item.id))
			text += ' The flagged files were checked and released by the maintainer: see `virus-check.json`.';
		else if (item.scan.result === SCANNED)
			text += ' The antivirus found no threat.';
		else
			text += ' Only the link is listed: the file was not scanned.';
	}

	const failed = (problems.get(item.id) ?? []).map((problem) => `- ${problem}`).join('\n');

	notices.push({ issue: item.id, body: failed ? `${text}\n\n${failed}` : text });
}

if (reported.length) {
	const reports = (await fetchIssues(REPORT_LABEL)).sort((a, b) => a.number - b.number);

	for (const issue of reported)
		notices.push({ issue: issue.number, body: removalNotice(issue, reports) });
}

// Posted by `notify.mjs` after the catalog is published.
if (noticesFile)
	await writeFile(noticesFile, JSON.stringify(notices));
