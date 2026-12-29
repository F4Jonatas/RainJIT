/**
 * Answers a new issue of the forms, already locked by the workflow, and closes
 * it. A report takes the resource out of the catalog with the `report` label.
 *
 * Environment:
 * - `GITHUB_REPOSITORY`: `owner/name`
 * - `GITHUB_TOKEN`: token that can write on the issues
 * - `ISSUE_NUMBER`: the new issue
 *
 * @file intake.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

const SUBMIT_LABEL = 'submit';
const REPORT_LABEL = 'report';

const repository = process.env.GITHUB_REPOSITORY;
const token = process.env.GITHUB_TOKEN;
const number = process.env.ISSUE_NUMBER;


/**
 * @param {string} method
 * @param {string} path - Path inside the repository.
 * @param {object} [body]
 * @returns {Promise<object|null>} `null` when there is nothing at the path.
 */
async function github(method, path, body) {
	const response = await fetch(`https://api.github.com/repos/${repository}/${path}`, {
		method,
		headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'catalog-builder' },
		body: body && JSON.stringify(body),
	});

	if (response.status === 404 || response.status === 410)
		return null;

	if (!response.ok)
		throw new Error(`GitHub API: HTTP ${response.status}`);

	return response.status === 204 ? {} : response.json();
}


function hasLabel(issue, name) {
	return issue.labels.some((label) => label.name === name);
}


function comment(body) {
	return github('POST', `issues/${number}/comments`, { body });
}


const issue = await github('GET', `issues/${number}`);
let reason = 'completed';

// Comments sent before the lock.
for (const entry of await github('GET', `issues/${number}/comments?per_page=100`)) {
	if (entry.user.type !== 'Bot' && entry.author_association !== 'OWNER')
		await github('DELETE', `issues/comments/${entry.id}`);
}

if (hasLabel(issue, SUBMIT_LABEL)) {
	await comment('Your submission is being checked by antivirus. This issue is locked, and the result will be posted here.');
}
else if (hasLabel(issue, REPORT_LABEL)) {
	const id = issue.body?.match(/^### Item Number\s+#?(\d+)\s*$/m)?.[1];
	const item = id ? await github('GET', `issues/${id}`) : null;

	if (item && !item.pull_request && hasLabel(item, SUBMIT_LABEL)) {
		await github('POST', `issues/${id}/labels`, { labels: [REPORT_LABEL] });
		await comment('The resource left the catalog.');
	}
	else {
		await comment('There is no resource with this number.');
		reason = 'not_planned';
	}
}

await github('PATCH', `issues/${number}`, { state: 'closed', state_reason: reason });
