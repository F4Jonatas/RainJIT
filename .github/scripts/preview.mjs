/**
 * Edits an issue after it is opened or changed.
 *
 * In any issue, a text with a blocked command is replaced by a notice. In a
 * submission, the image links of the preview field also become Markdown images,
 * so they are shown, and the issue ends with a link to report it.
 *
 * Only a link alone on its line, with the extension of an image, is changed.
 * The link to report opens the form with the number of the item. `catalog.mjs`
 * ignores what comes after its mark. The edit is made with the token of the
 * workflow, so it starts no other run.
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

import { findBlocked, REMOVED_TEXT, REMOVED_TITLE } from './scan.mjs';

const PREVIEW_TITLE = '### Preview / Screenshot (optional)';
const NEXT_TITLE = '### Dependencies';
const IMAGE_LINK = /^[ \t]*<?(https?:\/\/[^\s<>"'()[\]]+)>?[ \t]*$/;
const IMAGE_EXTENSION = /\.(png|jpe?g|gif|webp|bmp)$/i;
const REPORT_MARK = '<!-- catalog:report -->';

const repository = process.env.GITHUB_REPOSITORY;
const token = process.env.GITHUB_TOKEN;
const number = process.env.ISSUE_NUMBER;
const reportLink = `https://github.com/${repository}/issues/new?template=report.yml&item_number=${number}&title=%5BReport%5D%3A+item+${number}`;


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


/**
 * Replaces each field with a blocked command and keeps the titles of the form.
 * When the command is only seen in the whole text, every field is replaced, but
 * not the number of a report.
 *
 * @param {string} body - Text of the issue.
 * @returns {string}
 */
function removeSuspicious(body) {
	const parts = body.split(/^(?=### )/m);
	let flagged = parts.filter(findBlocked);

	if (!flagged.length)
		flagged = parts.filter((part) => !/^### Item Number\s+#?\d+\s*$/.test(part));

	return parts.map((part) => {
		if (!flagged.includes(part))
			return part;

		const title = part.match(/^### [^\n]*\n/)?.[0];
		return `${title ? `${title}\n` : ''}${REMOVED_TEXT}\n\n`;
	}).join('').trimEnd();
}


// The issue is read now, not taken from the event, to keep a newer edit.
const current = await issue('GET');
const body = current.body ?? '';
const changes = {};
let safe = body;

if (findBlocked(`${current.title}\n${body}`)) {
	const inTitle = findBlocked(current.title);
	const inBody = findBlocked(body);

	// A command split between both is only removed by replacing both.
	if (inTitle || !inBody)
		changes.title = REMOVED_TITLE;

	if (inBody || !inTitle)
		safe = removeSuspicious(body);
}

const submission = current.labels.some((label) => label.name === 'submit');
const lines = safe.split('\n');
const start = submission ? lines.findIndex((line) => line.trimEnd() === PREVIEW_TITLE) : -1;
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

let text = lines.join('\n');
// Only an issue written by the form gets the link.
const missing = start >= 0 && end >= 0 && !text.includes(reportLink);

if (missing)
	text = `${text.trimEnd()}\n\n${REPORT_MARK}\n\n---\n\nSomething wrong with this resource? [**Report it**](${reportLink}).`;

if (text !== body)
	changes.body = text;

if (Object.keys(changes).length)
	await issue('PATCH', changes);

console.log(`${changed} image link(s) changed${missing ? ', report link added' : ''}${safe !== body ? ', suspicious text removed' : ''}`);
