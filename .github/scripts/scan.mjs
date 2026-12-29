/**
 * Looks for threats in a link and in the file it gives: VirusTotal for both,
 * ClamAV for the file. Nothing of the file is ever run.
 *
 * Archives are listed with 7-Zip. An archive inside another is read from the
 * standard output of 7-Zip, so no name taken from an archive is used on disk.
 *
 * `clamscan` and `7z` must be installed. Environment:
 * - `VIRUSTOTAL_API_KEY`: key of the VirusTotal API
 *
 * @file scan.mjs
 * @author F4Jonatas
 * @license GPL v2.0 License
 */

import { execFile } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { extname, join } from 'node:path';

const API = 'https://www.virustotal.com/api/v3/';
// A single engine is often wrong, mostly about unsigned DLL files.
const MIN_DETECTIONS = 2;
// The free key allows 4 requests per minute.
const REQUEST_INTERVAL_MS = 15500;
const ANALYSIS_ATTEMPTS = 5;
const ANALYSIS_WAIT_MS = 60000;
const DIRECT_UPLOAD_BYTES = 32 * 1024 * 1024;
const MAX_UNPACKED_BYTES = 500 * 1024 * 1024;
const MAX_ENTRIES = 10000;
const MAX_DEPTH = 3;
const MAX_LISTED = 100;
const ARCHIVE = /\.(rmskin|zip|7z|rar)$/i;
const EXECUTABLE = /\.(exe|dll|bat|cmd|com|scr|msi|ps1|psm1|vbs|vbe|jse|wsf|hta|jar|lnk)$/i;

/** The scan did not finish: it is tried again on another run. */
export class Pending extends Error {
	/**
	 * @param {string} message
	 * @param {boolean} [quota] - No other scan can be made in this run.
	 */
	constructor(message, quota = false) {
		super(message);
		this.quota = quota;
	}
}

let lastRequest = 0;


function sleep(milliseconds) {
	return new Promise((resolve) => setTimeout(resolve, milliseconds));
}


/**
 * @param {string} path - Path of the API, or a full address it gave.
 * @param {object} [options] - Options of `fetch`.
 * @returns {Promise<object|null>} `data` of the answer, `null` when unknown.
 */
async function virustotal(path, options = {}) {
	await sleep(Math.max(lastRequest + REQUEST_INTERVAL_MS - Date.now(), 0));
	lastRequest = Date.now();

	const response = await fetch(new URL(path, API), {
		...options,
		headers: { 'x-apikey': process.env.VIRUSTOTAL_API_KEY },
	});

	if (response.status === 404)
		return null;

	if (response.status === 429)
		throw new Pending('the limit of VirusTotal was reached', true);

	if (!response.ok)
		throw new Error(`VirusTotal HTTP ${response.status}`);

	return (await response.json()).data;
}


function detections(stats) {
	return (stats?.malicious ?? 0) + (stats?.suspicious ?? 0);
}


function analyzed(stats) {
	return detections(stats) + (stats?.harmless ?? 0) + (stats?.undetected ?? 0) > 0;
}


/**
 * @param {string} url
 * @returns {Promise<string|null>} The threat of a link VirusTotal knows.
 */
export async function scanUrl(url) {
	const report = await virustotal(`urls/${Buffer.from(url).toString('base64url')}`);
	const count = detections(report?.attributes.last_analysis_stats);

	return count >= MIN_DETECTIONS ? `${count} engines of VirusTotal flag the link` : null;
}


/**
 * Sends a file VirusTotal does not know and waits for its analysis.
 *
 * @param {string} name
 * @param {Buffer} data
 * @param {string} sha256
 * @returns {Promise<object>} How many engines gave each answer.
 */
async function fileStats(name, data, sha256) {
	const known = await virustotal(`files/${sha256}`);

	if (known && analyzed(known.attributes.last_analysis_stats))
		return known.attributes.last_analysis_stats;

	let analysis = null;

	if (!known) {
		const form = new FormData();
		form.append('file', new Blob([data]), name);

		const address = data.length > DIRECT_UPLOAD_BYTES ? await virustotal('files/upload_url') : 'files';
		analysis = await virustotal(address, { method: 'POST', body: form });
	}

	for (let attempt = 0; attempt < ANALYSIS_ATTEMPTS; attempt++) {
		await sleep(ANALYSIS_WAIT_MS);

		if (analysis) {
			const report = await virustotal(`analyses/${analysis.id}`);

			if (report?.attributes.status === 'completed')
				return report.attributes.stats;
		}
		else {
			const report = await virustotal(`files/${sha256}`);

			if (analyzed(report?.attributes.last_analysis_stats))
				return report.attributes.last_analysis_stats;
		}
	}

	throw new Pending('VirusTotal has not finished the analysis');
}


/**
 * @returns {Promise<{code: number|string, stdout: string|Buffer}>} Result of a
 *   program, also when it ends with an error code.
 */
function run(command, args, options = {}) {
	return new Promise((resolve) => {
		execFile(command, args, { maxBuffer: 64 * 1024 * 1024, ...options }, (error, stdout) => {
			resolve({ code: error ? error.code : 0, stdout });
		});
	});
}


/**
 * @param {string} path
 * @returns {Promise<string|null>} What ClamAV found. Encrypted files and files
 *   too large for it are reported too.
 */
async function clamav(path) {
	const { code, stdout } = await run('clamscan', ['--no-summary', '--alert-encrypted=yes', '--alert-exceeds-max=yes', path]);

	if (code === 0)
		return null;

	if (code !== 1)
		throw new Error(`clamscan failed (${code})`);

	const names = [...stdout.matchAll(/: (\S+) FOUND\s*$/gm)].map((match) => match[1]);
	return `ClamAV: ${names.join(', ') || 'threat found'}`;
}


/**
 * @param {string} path - Archive.
 * @returns {Promise<object[]|null>} Its files, `null` when it cannot be opened.
 */
async function listArchive(path) {
	// The code 1 is a warning, given for the data at the end of a `.rmskin`.
	const { code, stdout } = await run('7z', ['l', '-slt', '-p-', '--', path]);
	const entries = stdout.split(/^----------\s*$/m)[1];

	if ((code !== 0 && code !== 1) || entries === undefined)
		return null;

	return entries
		.split(/\r?\n\r?\n/)
		.map((block) => Object.fromEntries([...block.matchAll(/^([^=\r\n]+?) = (.*?)\r?$/gm)].map((match) => [match[1], match[2]])))
		.filter((entry) => entry.Path && entry.Folder !== '+' && !entry.Attributes?.startsWith('D'));
}


/**
 * @param {string} path - Archive.
 * @param {string} prefix - Path of the archive inside the first one.
 * @param {number} depth
 * @param {object} found - `threats`, `executables` and the totals, changed in
 *   place.
 */
async function readArchive(path, prefix, depth, found) {
	const entries = await listArchive(path);

	if (!entries) {
		found.threats.push('an archive could not be opened');
		return;
	}

	found.entries += entries.length;
	found.bytes += entries.reduce((sum, entry) => sum + Number(entry.Size || 0), 0);

	if (entries.some((entry) => entry.Encrypted === '+')) {
		found.threats.push('an archive has a password');
		return;
	}

	if (found.entries > MAX_ENTRIES || found.bytes > MAX_UNPACKED_BYTES) {
		found.threats.push('an archive is too large to be checked');
		return;
	}

	for (const entry of entries) {
		if (EXECUTABLE.test(entry.Path))
			found.executables.push(prefix + entry.Path);

		if (!ARCHIVE.test(entry.Path))
			continue;

		if (depth >= MAX_DEPTH) {
			found.threats.push('archives are nested too deeply');
			return;
		}

		const { code, stdout } = await run('7z', ['e', '-so', '-p-', '-spd', '--', path, entry.Path], {
			encoding: 'buffer',
			maxBuffer: MAX_UNPACKED_BYTES,
		});

		if (code !== 0 && code !== 1) {
			found.threats.push('an archive could not be opened');
			return;
		}

		const nested = join(found.folder, `${++found.nested}${extname(entry.Path).toLowerCase()}`);
		await writeFile(nested, stdout);
		await readArchive(nested, `${prefix}${entry.Path}/`, depth + 1, found);
	}
}


/**
 * @param {string} name - File name, already safe to use on disk.
 * @param {Buffer} data
 * @returns {Promise<{threats: string[], executables: string[], sha256: string}>}
 *   Without threats, no engine recognized any.
 */
export async function scanFile(name, data) {
	const folder = await mkdtemp(join(tmpdir(), 'scan-'));

	try {
		const path = join(folder, `file${extname(name).toLowerCase()}`);
		const found = { folder, threats: [], executables: [], entries: 0, bytes: 0, nested: 0 };
		const sha256 = createHash('sha256').update(data).digest('hex');

		await writeFile(path, data);

		const virus = await clamav(path);

		if (virus)
			found.threats.push(virus);

		if (ARCHIVE.test(name))
			await readArchive(path, '', 1, found);
		else if (EXECUTABLE.test(name))
			found.executables.push(name);

		if (!found.threats.length) {
			const count = detections(await fileStats(name, data, sha256));

			if (count >= MIN_DETECTIONS)
				found.threats.push(`${count} engines of VirusTotal flag the file`);
		}

		return { threats: found.threats, executables: found.executables.slice(0, MAX_LISTED), sha256 };
	}
	finally {
		await rm(folder, { recursive: true, force: true });
	}
}
