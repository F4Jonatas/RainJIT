/**
 * Turns the image links of the preview field into Markdown images, so they are
 * shown in the issue.
 *
 * Only a link alone on its line, with the extension of an image, is changed.
 * The edit is made with the token of the workflow, so it starts no other run.
 *
 * Environment:
 * - `GITHUB_REPOSITORY`: `owner/name`
 * - `GITHUB_TOKEN`: token that can edit the issue
 * - `ISSUE_NUMBER`: issue written by the form
 *
 * @file preview.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

const PREVIEW_TITLE = '### Preview / Screenshot (optional)';
const NEXT_TITLE = '### Dependencies';
const IMAGE_LINK = /^[ \t]*<?(https?:\/\/[^\s<>"'()[\]]+)>?[ \t]*$/;
const IMAGE_EXTENSION = /\.(png|jpe?g|gif|webp|bmp)$/i;

const repository = process.env.GITHUB_REPOSITORY;
const token = process.env.GITHUB_TOKEN;
const number = process.env.ISSUE_NUMBER;


/**
 * @param {string} method
 * @param {object} [body]
 * @returns {Promise<object>} The issue, as returned by the REST API.
 */
async function issue(method, body) {
	const response = await fetch(`https://api.github.com/repos/${repository}/issues/${number}`, {
		method,
		headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'catalog-builder' },
		body: body && JSON.stringify(body),
	});

	if (!response.ok)
		throw new Error(`GitHub API: HTTP ${response.status}`);

	return response.json();
}


/**
 * @param {string} line - Line of the preview field.
 * @returns {string} The line with its image link written as a Markdown image.
 */
function toImage(line) {
	const link = line.match(IMAGE_LINK)?.[1];

	if (!link || !URL.canParse(link))
		return line;

	const url = new URL(link);

	if (!IMAGE_EXTENSION.test(url.pathname))
		return line;

	// The page of a file on GitHub is not the image itself.
	if (url.hostname === 'github.com')
		url.pathname = url.pathname.replace(/^(\/[^/]+\/[^/]+)\/blob\//, '$1/raw/');

	return `![preview](${url.href})`;
}


// The body is read now, not taken from the event, to keep a newer edit.
const { body } = await issue('GET');
const lines = (body ?? '').split('\n');
const start = lines.findIndex((line) => line.trimEnd() === PREVIEW_TITLE);
const end = lines.findIndex((line, index) => index > start && line.trimEnd() === NEXT_TITLE);
let changed = 0;

if (start >= 0 && end >= 0) {
	for (let index = start + 1; index < end; index++) {
		const ending = lines[index].endsWith('\r') ? '\r' : '';
		const line = lines[index].slice(0, lines[index].length - ending.length);
		const image = toImage(line);

		if (image !== line) {
			lines[index] = image + ending;
			changed++;
		}
	}
}

if (changed)
	await issue('PATCH', { body: lines.join('\n') });

console.log(`${changed} image link(s) changed`);
