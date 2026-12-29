# 06 — Dictionary

Mestiora reads StarDict dictionaries installed by the reader. Lookup is local;
only browsing and downloading a dictionary package uses the network.

## Installed dictionaries

Dictionaries live in `<library root>/.ascbook/dictionaries/` with a
`catalog.json` index that records the installed packages and the active
dictionary.

- One dictionary is active at a time. Lookup uses the active dictionary.
- Packages can be imported from a `.zip` or `.tar.xz` StarDict archive. The
  import picker selects `.zip` files; the package importer accepts both.
- A valid package must contain exactly one `.ifo` file with its `.idx`
  (optionally gzip/dictzip compressed) and `.dict` companions. A `.syn` file is
  optional.
- Import limits: 1 GiB expanded size and 10,000 archive entries.
- License and attribution files in the package are preserved.
- Imported packages report their name, word count, and language from the
  StarDict header.

Dictionaries can be imported, selected, and removed from Settings → Dictionary.
Removing the active dictionary leaves no active dictionary until another is
selected.

## Lookup

Selecting text in the EPUB reader and opening Dictionary, or using the
Dictionary action in the PDF reader's selection menu, opens a bottom sheet.

- The query is trimmed and looked up in the active dictionary.
- The sheet lists matching headwords and definitions. HTML or entity-escaped
  definitions are converted to readable text.
- Distinct states are shown for no match, no installed dictionary, and import
  or read errors.
- Reader instances are cached (two at most) so repeated lookups stay fast.
- Prepared index metadata and decompressed indexes are cached on disk beside
  the dictionary (`.ascbook-cache`), and imports and readers prewarm the active
  dictionary so the first lookup is fast.

Lookup never uses the network.

## Catalog

Settings → Dictionary → Browse catalog offers packages from two sources:

| Source | Contents |
|--------|----------|
| FreeDict | The `freedict.org` database of bilingual dictionaries, limited to `download.freedict.org` StarDict packages verified with SHA-512 |
| reader-dict | The `en-en` English dictionary from the `DanielGregorini/koreader-dicts` GitHub release, verified with SHA-256 |

Catalog behavior:

- HTTPS only, with host allowlists per source.
- A source failure produces a warning; the rest of the catalog still loads.
- Search filters by title, id, provider, and source.
- Downloading shows the license and requires confirmation.
- Downloads stream to a temporary file, verify size and checksum, then install.
- Reinstalling a catalog entry replaces the existing copy; if it was active,
  it stays active.
- Failure states offer retry; a download can be cancelled.

Network limits: 20-second connect timeout, 60-second request timeout, a 20 MB
catalog cap, a 1 GiB download cap, and at most five redirects.

## Privacy

Dictionary packages are optional. Reading, statistics, metadata, notes, and
backup work without any network access. Fetching the catalog and downloading a
package are the only requests the app makes for dictionaries; no account or
usage data is sent.
