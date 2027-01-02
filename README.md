
<div align="center">

  # Catalog

  ### Rainmeter modules and Skins in a single JSON

</div>

<br>
<br>

## Summary
<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
- [Motivation](#motivation)
- [JSON Schema](#json-schema)
- [Submit a Resource](#submit-a-resource)
- [Antivirus Check](#antivirus-check)
- [Virus Check File](#virus-check-file)
- [Report or Remove](#report-or-remove)
- [License](#license)

</details>

<br>
<br>


## Overview

This branch holds the **RainJIT** catalog: a list of modules and Skins for **Rainmeter**, sent by the community and published as one JSON file. Any Skin, script or site may read it to find resources and download them.

<br>
<br>


## Motivation

The **Rainmeter** community creates great work and shares it in many places, such as the official forum, DeviantArt, Discord servers and personal sites. This catalog does not replace any of them. It adds one more way to discover what people choose to share, all at a single address.

The data is also yours to build with. Anyone can read `catalog.json` to create their own Skins, such as a resource browser or a downloader, with the look and features they prefer. It works for scripts and websites too.

<br>
<br>


## JSON Schema

```json
{
  "schemaVersion": 1,
  "updatedAt": "2026-12-28T18:00:00Z",
  "items": [
    {
      "id": 42,
      "name": "Example Skin",
      "type": "rmskin",
      "description": "A clock with weather.",
      "preview": [ "https://raw.githubusercontent.com/F4Jonatas/RainJIT/catalog/files/42/preview/1.png" ],
      "authors": [ "F4Jonatas" ],
      "repositoryOwner": null,
      "license": "MIT",
      "dependencies": [ "RainJIT (latest)" ],
      "rainmeterVersion": "4.5+",
      "link": "https://example.com/example.rmskin",
      "source": "other",
      "directDownload": true,
      "download": "https://raw.githubusercontent.com/F4Jonatas/RainJIT/catalog/files/42/example.rmskin",
      "scan": {
        "version": 2,
        "result": "virus-scanned",
        "sha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
        "executables": [ "Plugins/64bit/Example.dll" ],
        "commands": [ "RunCommand" ]
      },
      "submittedBy": "f4jonatas",
      "issue": "https://github.com/F4Jonatas/RainJIT/issues/42",
      "createdAt": "2026-12-28T15:00:00Z",
      "updatedAt": "2026-12-28T17:30:00Z"
    }
  ]
}
```

### Root

| Key             | Type     | Description                                   |
| :--             | :--:     | :--                                           |
| `schemaVersion` | _number_ | Version of this format                        |
| `updatedAt`     | _string_ | Last change of the catalog (ISO 8601, UTC)    |
| `items`         | _array_  | The resources                                 |

### Item

| Key              | Type           | Description                                                        |
| :--              | :--:           | :--                                                                |
| `id`             | _number_       | Issue number. It never changes                                     |
| `name`           | _string_       | Resource name                                                      |
| `type`           | _string_       | `dll`, `lua`, `rmskin`, `zip` or `other`                           |
| `description`    | _string_       | Description, as plain text without links                           |
| `preview`        | _array_        | Checked copies of the images, up to 5. Empty when there is none    |
| `authors`        | _array_        | Authors or copyright holders                                       |
| `repositoryOwner` | _string\|null_ | Owner of the GitHub repository of `link`. `null` for other sites  |
| `license`        | _string_       | License of the GitHub repository (SPDX identifier), or the one chosen in the form |
| `dependencies`   | _array_        | What the resource needs. Empty when standalone                     |
| `rainmeterVersion` | _string\|null_ | `4.5+`, `5.0+` or `4.5` (does not work on 5.0). `null` for any version |
| `link`           | _string_       | Address sent by the submitter                                      |
| `source`         | _string_       | Origin of `link`: `forum`, `deviantart`, `github`, `discord` or `other` |
| `directDownload` | _boolean_      | `true` when `link` points to a file                                |
| `download`       | _string\|null_ | The scanned copy kept by the catalog. `null` when there is no direct file or it is larger than 50 MB |
| `scan`           | _object_       | `version` of the rules, `result` (`virus-scanned` or `not-scanned`), `sha256` of the scanned file, `executables` found inside it and `commands` its scripts use (`RunCommand`, `os.execute`, `io.popen`) |
| `submittedBy`    | _string_       | GitHub user who sent it                                            |
| `issue`          | _string_       | Address of the issue                                               |
| `createdAt`      | _string_       | When it was submitted                                              |
| `updatedAt`      | _string_       | Last edit of the submission text                                   |

---

<br>
<br>


## Submit a Resource

1. Open the [**submission form**](https://github.com/F4Jonatas/RainJIT/issues/new?template=submit.yml).
2. Fill it in and send it.

The issue is locked and closed, the resource is checked, and the result is posted on the issue. There is no approval step.

> [!NOTE]
> Files larger than 50 MB are not copied to the catalog, only the link is kept.

---

<br>
<br>


## Antivirus Check

Every submission is checked before it enters the catalog. Nothing in it is run.

<div align="center">
  <img alt="Resource submission and moderation flow" src="https://raw.githubusercontent.com/F4Jonatas/RainJIT/catalog/assets/resource-submission-flow-dark.svg" width="700">
</div>


- **Links:** the resource link and any link in the text are looked up on VirusTotal. Links in the text are not published.
- **File:** it is downloaded, opened and scanned with ClamAV and VirusTotal.
- **Commands:** texts and scripts with commands that download and run code, such as `iex` with a download or an encoded PowerShell command, are blocked. A blocked command written in any issue is removed from its text, and a submission with one stays out.
- **Images:** only real images that pass the scan are published.
- **Release:** the maintainer may release a flagged file after checking that nothing in it is suspicious. Only files can be released, not links or texts.

| Label           | Meaning                                                                     |
| :--             | :--                                                                         |
| `virus-scanned` | No threat was recognized. The resource is in the catalog                    |
| `virus-suspect` | A threat or a blocked command was found, or the file could not be opened. It stays out |
| `not-scanned`   | The link is not a file, or it is larger than 50 MB. Only the link is listed |

> [!CAUTION]
> A clean result is not a guarantee: new or custom-made malicious code may not be recognized. Whoever submits a resource is responsible for its content. Download only what you trust.

---

<br>
<br>


## Virus Check File

[`virus-check.json`](https://raw.githubusercontent.com/F4Jonatas/RainJIT/catalog/virus-check.json) lists the files the check flagged and why. It is open so anyone can see what gets flagged and, with time, write more transparent scripts.

A file released by the maintainer stays in this list, with `released` set to `true`. The release belongs to that exact content: a changed file is checked again.

```json
{
  "schemaVersion": 1,
  "updatedAt": "2026-12-29T12:00:00Z",
  "files": [
    {
      "item": 42,
      "issue": "https://github.com/F4Jonatas/RainJIT/issues/42",
      "file": "Skins/Example/download.ps1",
      "sha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
      "reason": "blocked commands: Invoke-Expression, Invoke-WebRequest",
      "released": true
    }
  ]
}
```

| Key        | Type      | Description                                      |
| :--        | :--:      | :--                                              |
| `item`     | _number_  | Number of the submission                         |
| `issue`    | _string_  | Address of the issue                             |
| `file`     | _string_  | File name, or its path inside the package        |
| `sha256`   | _string_  | Hash of the content of the file                  |
| `reason`   | _string_  | Why it was flagged                               |
| `released` | _boolean_ | `true` when the maintainer released it           |

---

<br>
<br>


## Report or Remove

To report a resource, or to remove your own, open the [**report form**](https://github.com/F4Jonatas/RainJIT/issues/new?template=report.yml) and give the item number, such as `42`, and the reason. The resource leaves the catalog at once.

The submitter is notified with a comment when the resource enters, changes or leaves the catalog.

<br>
<br>


## License

The **RainJIT** catalog and this document are licensed under the [**GPL v2.0 license**](https://github.com/F4Jonatas/RainJIT/blob/main/LICENSE).<br>
Copyright (C) 2026 [**F4Jonatas**](https://github.com/F4Jonatas).

The files in `files/` belong to their authors and keep their own license, as stated in each submission. The license of this catalog does not apply to them.

<br>
