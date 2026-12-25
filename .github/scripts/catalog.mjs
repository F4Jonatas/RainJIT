/**
 * Builds `catalog.json` and keeps a copy of the downloadable files.
 *
 * Every open issue with the `submit` label, and without the `report` label,
 * becomes one item. The body of the issue is the one written by the form
 * `.github/ISSUE_TEMPLATE/submit.yml`. The result is written into the checkout
 * of the `catalog` branch, and the workflow publishes it.
 *
 * Each item may have copies in `files/<id>/`: the resource itself and, in
 * `preview/`, its images. For links to GitHub, the license and the owner of the
 * repository are read again on every run.
 *
 * Environment:
 * - `GITHUB_REPOSITORY`: `owner/name`
 * - `GITHUB_TOKEN`: token that can read the issues
 * - `CATALOG_DIR`: folder with the checkout of the `catalog` branch
 * - `NOTICES_FILE`: where the comments for the submitters are written
 *
 * @file catalog.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

import { access, mkdir, readdir, readFile, rm, writeFile } from 'node:fs/promises';
import { isIP } from 'node:net';
import { join } from 'node:path';

const SCHEMA_VERSION = 1;
const SUBMIT_LABEL = 'submit';
const REPORT_LABEL = 'report';
const REPORT_COMMAND = /^\/report[ \t]+(?=\S)/i;
const BRANCH = 'catalog';
const MAX_FILE_BYTES = 50 * 1024 * 1024;
const DOWNLOAD_TIMEOUT_MS = 120000;
const FILE_EXTENSION = /\.(rmskin|zip|7z|rar|dll|lua)$/i;

const IMAGE_TYPES = {
	'image/png': 'png',
	'image/jpeg': 'jpg',
	'image/gif': 'gif',
	'image/webp': 'webp',
	'image/bmp': 'bmp',
};

// Titles of the form fields, in the order of `submit.yml`.
const FIELDS = [
	['name', 'Resource Name'],
	['type', 'Resource Type'],
	['link', 'Resource Link'],
	['description', 'Description'],
	['preview', 'Preview / Screenshot (optional)'],
	['dependencies', 'Dependencies'],
	['authors', 'Copyright'],
	['license', 'License'],
];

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
 * Reads the open submissions.
 *
 * @returns {Promise<object[]>} Issues, as returned by the GraphQL API.
 */
async function fetchIssues() {
	const [owner, name] = repository.split('/');
	const query = `
		query($owner: String!, $name: String!, $cursor: String) {
			repository(owner: $owner, name: $name) {
				issues(first: 100, after: $cursor, states: OPEN, labels: ["${SUBMIT_LABEL}"]) {
					pageInfo { hasNextPage endCursor }
					nodes {
						number url body createdAt
						author { login }
						labels(first: 50) { nodes { name } }
						userContentEdits(first: 100) { nodes { editedAt editor { login } } }
					}
				}
			}
		}`;

	const issues = [];
	let cursor = null;

	do {
		const data = await graphql(query, { owner, name, cursor });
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
	const lines = (body ?? '').replace(/\r\n?/g, '\n').split('\n');
	const content = {};
	let next = 0;
	let current = null;

	for (const line of lines) {
		if (next < FIELDS.length && line.trimEnd() === `### ${FIELDS[next][1]}`) {
			current = FIELDS[next++][0];
			content[current] = [];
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
 * @param {URL} url
 * @returns {boolean} Whether the address looks like a file.
 */
function isFileAddress(url) {
	return FILE_EXTENSION.test(url.pathname)
		|| (url.hostname === 'forum.rainmeter.net' && url.pathname === '/download/file.php');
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
			throw new Error('file larger than the limit');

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

	const name = fileName(response, url);

	if (!FILE_EXTENSION.test(name))
		return null;

	return { name, data: await readBody(response) };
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
 * Fills `directDownload` and `download` of an item.
 *
 * The copy is downloaded again only when the link or the submission changed.
 *
 * @param {object} item - Item of the catalog, changed in place.
 * @param {URL} url - Address of the item.
 * @param {object|undefined} previous - Same item in the published catalog.
 */
async function keepCopy(item, url, previous) {
	const folder = join(catalogDir, 'files', String(item.id));

	if (previous?.download && previous.link === item.link && previous.updatedAt === item.updatedAt) {
		const name = decodeURIComponent(previous.download.split('/').pop());

		if (await exists(join(folder, name))) {
			item.directDownload = true;
			item.download = previous.download;
			return;
		}
	}

	// The old copy goes away, the `preview` folder stays.
	for (const entry of await readdir(folder, { withFileTypes: true }).catch(() => [])) {
		if (entry.isFile())
			await rm(join(folder, entry.name), { force: true });
	}

	if (!isFileAddress(url) || !isSafe(url))
		return;

	try {
		const file = await download(url);

		if (!file)
			return;

		item.directDownload = true;
		await mkdir(folder, { recursive: true });
		await writeFile(join(folder, file.name), file.data);
		item.download = copyAddress(item.id, file.name);
	}
	catch (error) {
		item.directDownload = true;
		addProblem(item.id, `The file was not copied: ${error.message}.`);
	}
}


/**
 * Replaces the addresses of `preview` with copies of the images.
 *
 * An image that cannot be copied keeps its original address and is tried again
 * on the next run.
 *
 * @param {object} item - Item of the catalog, changed in place.
 * @param {object|undefined} previous - Same item in the published catalog.
 */
async function keepPreview(item, previous) {
	const folder = join(catalogDir, 'files', String(item.id), 'preview');
	const unchanged = previous?.updatedAt === item.updatedAt;
	const prefix = copyAddress(item.id, 'preview', '');

	if (!unchanged)
		await rm(folder, { recursive: true, force: true });

	for (const [index, address] of item.preview.entries()) {
		const copy = unchanged ? previous.preview[index] : undefined;

		if (copy?.startsWith(prefix) && await exists(join(folder, copy.slice(prefix.length)))) {
			item.preview[index] = copy;
			continue;
		}

		try {
			const url = new URL(address);

			if (!isSafe(url))
				throw new Error('blocked address');

			const response = await request(url);
			const type = (response.headers.get('content-type') ?? '').split(';')[0];
			const extension = IMAGE_TYPES[type];

			if (!extension)
				throw new Error('not an image');

			const data = await readBody(response);
			const name = `${index + 1}.${extension}`;

			await mkdir(folder, { recursive: true });
			await writeFile(join(folder, name), data);
			item.preview[index] = copyAddress(item.id, 'preview', name);
		}
		catch (error) {
			addProblem(item.id, `Image ${index + 1} was not copied: ${error.message}.`);
		}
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
		if (previous?.link === item.link) {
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
 * @returns {{item: object, url: URL}|null} `null` without a name and a link.
 */
function toItem(issue) {
	const form = parseForm(issue.body);
	const url = toUrl(form.link);

	if (!form.name || !url)
		return null;

	const dependencies = [...form.dependencies.matchAll(/^- \[[xX]\] (.+)$/gm)]
		.map((match) => match[1].trim())
		.filter((dependency) => !dependency.startsWith('None'));

	const item = {
		id: issue.number,
		name: plainText(form.name),
		type: TYPES[form.type] ?? 'other',
		description: plainText(form.description),
		preview: [...new Set(form.preview.match(/https?:\/\/[^\s<>"'()[\]]+/g) ?? [])],
		authors: form.authors.split(';').map((author) => author.trim()).filter(Boolean),
		repositoryOwner: null,
		license: form.license,
		dependencies,
		link: url.href,
		source: sourceOf(url),
		directDownload: false,
		download: null,
		submittedBy: issue.author?.login ?? 'ghost',
		issue: issue.url,
		createdAt: issue.createdAt,
		updatedAt: lastChange(issue),
	};

	return { item, url };
}


/**
 * The notice of an item that left the catalog with the `report` label.
 *
 * The reason comes from the `/report` comment, only when the label was added by
 * the workflow. A label added by hand has no reason.
 *
 * @param {number} id - Number of the issue.
 * @returns {Promise<string>} Text of the comment.
 */
async function removalNotice(id) {
	const [owner, name] = repository.split('/');
	const { repository: data } = await graphql(`
		query($owner: String!, $name: String!, $number: Int!) {
			repository(owner: $owner, name: $name) {
				issue(number: $number) {
					comments(last: 100) { nodes { body author { login } } }
					timelineItems(last: 50, itemTypes: [LABELED_EVENT]) {
						nodes { ... on LabeledEvent { label { name } actor { login } } }
					}
				}
			}
		}`, { owner, name, number: id });

	const text = 'Your submission was removed from the catalog after a report.';
	const labeled = data.issue.timelineItems.nodes.findLast((event) => event.label.name === REPORT_LABEL);
	const command = data.issue.comments.nodes.findLast((comment) => REPORT_COMMAND.test(comment.body));

	if (!labeled?.actor?.login.startsWith('github-actions') || !command)
		return text;

	// Inside a code block the reason cannot mention anyone or change the layout.
	const reason = command.body.replace(REPORT_COMMAND, '').replaceAll('`', "'").trim().slice(0, 1000);

	return `${text}\n\nReported by @${command.author?.login ?? 'ghost'}. Reason:\n\n\`\`\`text\n${reason}\n\`\`\``;
}


const catalogFile = join(catalogDir, 'catalog.json');
const published = await readFile(catalogFile, 'utf8').then(JSON.parse, () => ({ items: [] }));
const previousItems = new Map(published.items.map((item) => [item.id, item]));
const items = [];
const notices = [];
const reported = [];

for (const issue of await fetchIssues()) {
	if (issue.labels.nodes.some((label) => label.name === REPORT_LABEL)) {
		if (previousItems.has(issue.number))
			reported.push(issue.number);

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

	const previous = previousItems.get(result.item.id);

	await readRepository(result.item, result.url, previous);
	await keepCopy(result.item, result.url, previous);
	await keepPreview(result.item, previous);
	items.push(result.item);
}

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

for (const item of items) {
	const previous = previousItems.get(item.id);

	if (previous && JSON.stringify(previous) === JSON.stringify(item))
		continue;

	const text = previous ? 'Your submission was updated in the catalog.' : 'Your submission is now in the catalog.';
	const failed = (problems.get(item.id) ?? []).map((problem) => `- ${problem}`).join('\n');

	notices.push({ issue: item.id, body: failed ? `${text}\n\n${failed}` : text });
}

for (const id of reported)
	notices.push({ issue: id, body: await removalNotice(id) });

// Posted by `notify.mjs` after the catalog is published.
if (noticesFile)
	await writeFile(noticesFile, JSON.stringify(notices));
