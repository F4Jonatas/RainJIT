/**
 * Looks for threats in a link and in the file it gives: VirusTotal for both,
 * ClamAV for the file, and a list of blocked commands for texts and scripts.
 * Nothing of the file is ever run.
 *
 * Archives are listed with 7-Zip. Scripts and archives inside another are read
 * from the standard output of 7-Zip, so no name taken from an archive is used
 * on disk.
 *
 * A file the maintainer released, known by its sha256, is still listed as
 * flagged, but is not a threat.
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
const MAX_THREATS = 10;
const ARCHIVE = /\.(rmskin|zip|7z|rar)$/i;
const EXECUTABLE = /\.(exe|dll|bat|cmd|com|scr|msi|ps1|psm1|vbs|vbe|jse|wsf|hta|jar|lnk)$/i;
const SCRIPT = /\.(ini|inc|lua|ps1|psm1|bat|cmd|vbs|vbe|js|jse|wsf|hta)$/i;
const MAX_SCRIPT_BYTES = 10 * 1024 * 1024;

// Running code together with downloading or building it is blocked. A
// `scriptblock` only counts when it is made from a text.
const RUNS = /\b(iex|invoke-expression)\b|\bscriptblock\]\s*::\s*create\b/i;
const FETCHES = /\b(irm|iwr|curl|wget|invoke-restmethod|invoke-webrequest|downloadstring|downloadfile|net\.webclient|webclient|frombase64string|new-object)\b/i;

// These are blocked alone.
const BLOCKED = [
	/\biex\s*\(/i,
	/-encodedcommand\b/i,
	/\s-(?:ec|en|enc)\s+["']?[A-Za-z0-9+/=]{40,}/i,
	/\bpowershell(?:\.exe)?\b.*\s-e\s+["']?[A-Za-z0-9+/=]{40,}/i,
	/\bmshta(?:\.exe)?\b.*(?:https?:|javascript:|vbscript:)/i,
	/\bcertutil(?:\.exe)?\b.*-urlcache\b/i,
	/\bbitsadmin(?:\.exe)?\b.*\/transfer\b/i,
	/\bregsvr32(?:\.exe)?\b.*\/i:\s*["']?https?:/i,
];

// Used by many honest Skins: they are only told in the catalog.
const LISTED = [
	['RunCommand', /\bRunCommand\b/i],
	['os.execute', /\bos\.execute\b/],
	['io.popen', /\bio\.popen\b/],
];

/** The scan did not finish: it is tried again on another run. */
// Takes the place of a text with a blocked command. GitHub shows it as a tag.
export const REMOVED_TEXT = '<kbd>A suspicious command was found in this text, so it was removed.</kbd>';
export const REMOVED_TITLE = 'Suspicious text removed';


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
 * @param {string} text
 * @returns {string[]} The blocked commands of the text, as written there.
 */
export function blockedCommands(text) {
	const matches = BLOCKED.map((pattern) => text.match(pattern));
	const runs = text.match(RUNS);
	const fetches = text.match(FETCHES);

	if (runs && fetches)
		matches.push(runs, fetches);

	return [...new Set(matches.filter(Boolean).map((match) => match[0].replace(/[`\r\n]/g, ' ').trim().slice(0, 60)))];
}


/**
 * @param {string} text
 * @returns {boolean} Whether the text has a blocked command.
 */
export function findBlocked(text) {
	return blockedCommands(text).length > 0;
}


function hashOf(data) {
	return createHash('sha256').update(data).digest('hex');
}


/**
 * Adds a flagged file to the result.
 *
 * @param {object} found - `flagged`, `threats` and `released`, changed in place.
 * @param {string} file - Path shown to people.
 * @param {string} sha256 - Of the content of the file.
 * @param {string} reason - Why it is flagged.
 * @param {string} threat - Sentence shown to the submitter.
 */
function flag(found, file, sha256, reason, threat) {
	const released = found.released.has(sha256);

	// The rest is listed after these are solved.
	if (!released && found.threats.length >= MAX_THREATS)
		return;

	found.flagged.push({ file, sha256, reason, released });

	if (!released)
		found.threats.push(threat);
}


/**
 * Looks for commands in a script. Skins are often written in UTF-16, so the
 * bytes are also read that way when they have zeros.
 *
 * @param {string} name - Path of the script, as shown to the submitter.
 * @param {Buffer} data
 * @param {object} found - Result of the scan, changed in place.
 */
function readScript(name, data, found) {
	const texts = [data.toString('utf8')];

	if (data.includes(0)) {
		const even = Buffer.from(data.subarray(0, data.length - (data.length % 2)));
		texts.push(even.toString('utf16le'));
		texts.push(even.swap16().toString('utf16le'));
	}

	const blocked = [...new Set(texts.flatMap(blockedCommands))];

	if (blocked.length) {
		const path = name.replace(/[`\r\n]/g, '').slice(-100);
		const list = blocked.map((command) => `\`${command}\``).join(', ');

		flag(found, path, hashOf(data), `blocked commands: ${blocked.join(', ')}`, `a blocked command (${list}) is in \`${path}\``);
	}

	for (const [command, pattern] of LISTED) {
		if (texts.some((text) => pattern.test(text)))
			found.commands.add(command);
	}
}


/**
 * @param {string} path - Archive.
 * @param {string} entry - File inside it.
 * @returns {Promise<Buffer|null>} Its content, `null` when it cannot be read.
 */
async function extract(path, entry) {
	const { code, stdout } = await run('7z', ['e', '-so', '-p-', '-spd', '--', path, entry], {
		encoding: 'buffer',
		maxBuffer: MAX_UNPACKED_BYTES,
	});

	return code === 0 || code === 1 ? stdout : null;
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
 * @param {object} found - `threats`, `executables`, `commands` and the totals,
 *   changed in place.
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

		if (SCRIPT.test(entry.Path)) {
			const content = Number(entry.Size || 0) <= MAX_SCRIPT_BYTES ? await extract(path, entry.Path) : null;

			if (content)
				readScript(prefix + entry.Path, content, found);
			else
				found.threats.push('a script could not be checked');
		}

		if (!ARCHIVE.test(entry.Path))
			continue;

		if (depth >= MAX_DEPTH) {
			found.threats.push('archives are nested too deeply');
			return;
		}

		const content = await extract(path, entry.Path);

		if (!content) {
			found.threats.push('an archive could not be opened');
			return;
		}

		const nested = join(found.folder, `${++found.nested}${extname(entry.Path).toLowerCase()}`);
		await writeFile(nested, content);
		await readArchive(nested, `${prefix}${entry.Path}/`, depth + 1, found);
	}
}


/**
 * @param {Buffer} data
 * @returns {string|null} Extension of the image the first bytes belong to.
 */
function imageType(data) {
	const head = data.subarray(0, 12).toString('latin1');

	if (head.startsWith('\x89PNG\r\n\x1a\n')) return 'png';
	if (head.startsWith('\xff\xd8\xff')) return 'jpg';
	if (/^GIF8[79]a/.test(head)) return 'gif';
	if (/^RIFF[\s\S]{4}WEBP/.test(head)) return 'webp';
	if (head.startsWith('BM')) return 'bmp';

	return null;
}


/**
 * The server may say anything, so the content is what tells an image.
 *
 * @param {Buffer} data
 * @returns {Promise<{extension: string|null, threat: string|null}>} Without an
 *   extension the data is not an image.
 */
export async function scanImage(data) {
	const folder = await mkdtemp(join(tmpdir(), 'scan-'));

	try {
		const path = join(folder, 'image');
		await writeFile(path, data);

		return { extension: imageType(data), threat: await clamav(path) };
	}
	finally {
		await rm(folder, { recursive: true, force: true });
	}
}


/**
 * @param {string} name - File name, already safe to use on disk.
 * @param {Buffer} data
 * @param {Set<string>} [released] - sha256 of the files the maintainer released.
 * @returns {Promise<{threats: string[], flagged: object[], executables: string[],
 *   commands: string[], sha256: string}>} Without threats, nothing was
 *   recognized or what was is released.
 */
export async function scanFile(name, data, released = new Set()) {
	const folder = await mkdtemp(join(tmpdir(), 'scan-'));

	try {
		const path = join(folder, `file${extname(name).toLowerCase()}`);
		const found = {
			folder, released, threats: [], flagged: [], executables: [], commands: new Set(),
			entries: 0, bytes: 0, nested: 0,
		};
		const sha256 = hashOf(data);

		await writeFile(path, data);

		const virus = await clamav(path);

		if (virus)
			flag(found, name, sha256, virus, virus);

		if (ARCHIVE.test(name)) {
			await readArchive(path, '', 1, found);
		}
		else {
			if (EXECUTABLE.test(name))
				found.executables.push(name);

			if (SCRIPT.test(name))
				readScript(name, data, found);
		}

		if (!found.threats.length) {
			const count = detections(await fileStats(name, data, sha256));

			if (count >= MIN_DETECTIONS) {
				const reason = `${count} engines of VirusTotal flag the file`;
				flag(found, name, sha256, reason, reason);
			}
		}

		return {
			threats: found.threats,
			flagged: found.flagged.slice(0, MAX_LISTED),
			executables: found.executables.slice(0, MAX_LISTED),
			commands: [...found.commands].sort(),
			sha256,
		};
	}
	finally {
		await rm(folder, { recursive: true, force: true });
	}
}
