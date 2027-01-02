#!/usr/bin/env bun
/**
 * Uploads built catalog MP3s and the manifest to the GitHub release.
 *
 * This is a manual publishing step. It never downloads audio. Run it only
 * after `bun tool/build_soundtrack_catalog.ts` has built the tracks you want
 * to publish:
 *
 *   bun tool/upload_soundtrack_catalog.ts --dry-run
 *   bun tool/upload_soundtrack_catalog.ts
 *
 * Requires the GitHub CLI (`gh`) authenticated for ardevdevts/ascbook.
 */
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import {
  SOUNDTRACK_CATALOG_RELEASE_TAG,
  SOUNDTRACK_CATALOG_RELEASE_URL,
} from "./soundtrack_catalog_spec.ts";

const REPO = "ardevdevts/ascbook";
const root = resolve(import.meta.dir, "..");
const manifestPath = join(root, "assets", "soundtrack", "catalog.json");
const audioDir = join(root, "build", "soundtrack_catalog", "audio");
const dryRun = process.argv.includes("--dry-run");

type ManifestTrack = {
  id: string;
  fileName: string;
  downloadUrl: string;
  sizeBytes: number;
  sha256: string;
};

function fail(message: string): never {
  console.error(`error: ${message}`);
  process.exit(1);
}

if (!existsSync(manifestPath)) {
  fail(`manifest not found at ${manifestPath}; run build_soundtrack_catalog.ts first`);
}
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const tracks: ManifestTrack[] = Array.isArray(manifest.tracks)
  ? manifest.tracks
  : [];
if (tracks.length === 0) {
  fail("the manifest has no built tracks to upload");
}

const uploadFiles: string[] = [];
for (const track of tracks) {
  const expectedUrl = `${SOUNDTRACK_CATALOG_RELEASE_URL}/${track.fileName}`;
  if (track.downloadUrl !== expectedUrl) {
    fail(
      `${track.id}: downloadUrl ${track.downloadUrl} does not match release URL ${expectedUrl}`,
    );
  }
  const filePath = join(audioDir, track.fileName);
  if (!existsSync(filePath)) {
    fail(`${track.id}: built audio missing at ${filePath}`);
  }
  const bytes = readFileSync(filePath);
  if (bytes.length !== track.sizeBytes) {
    fail(
      `${track.id}: size mismatch (manifest ${track.sizeBytes}, file ${bytes.length})`,
    );
  }
  const sha256 = createHash("sha256").update(bytes).digest("hex");
  if (sha256 !== track.sha256) {
    fail(
      `${track.id}: checksum mismatch (manifest ${track.sha256}, file ${sha256})`,
    );
  }
  uploadFiles.push(filePath);
}
uploadFiles.push(join(root, "build", "soundtrack_catalog", "catalog.json"));

const totalBytes = tracks.reduce((sum, track) => sum + track.sizeBytes, 0);
console.log(
  `${tracks.length} track(s), ${(totalBytes / (1024 * 1024)).toFixed(2)} MB total.`,
);
console.log(`Release: ${SOUNDTRACK_CATALOG_RELEASE_URL}`);

const expectedAssets = new Set([
  ...tracks.map((track) => track.fileName),
  "catalog.json",
]);

if (dryRun) {
  console.log("Dry run: verified every built file against the manifest.");
  console.log("Would run:");
  console.log(`  gh release view ${SOUNDTRACK_CATALOG_RELEASE_TAG} -R ${REPO}`);
  console.log(
    `  gh release create ${SOUNDTRACK_CATALOG_RELEASE_TAG} -R ${REPO} --title "Soundtrack catalog v1" --notes "..."`,
  );
  console.log(
    `  gh release upload ${SOUNDTRACK_CATALOG_RELEASE_TAG} -R ${REPO} --clobber <files>`,
  );
  console.log(
    `  remove any release assets not listed in the new manifest (keeping ${expectedAssets.size} files)`,
  );
  process.exit(0);
}

function run(args: string[], allowFailure = false): boolean {
  const result = spawnSync("gh", args, { stdio: "inherit" });
  if (result.status !== 0 && !allowFailure) {
    fail(`gh ${args.join(" ")} failed with exit code ${result.status}`);
  }
  return result.status === 0;
}

function ghOutput(args: string[]): string {
  const result = spawnSync("gh", args, { encoding: "utf8" });
  if (result.status !== 0) {
    fail(`gh ${args.join(" ")} failed with exit code ${result.status}`);
  }
  return result.stdout;
}

const releaseExists = run(
  ["release", "view", SOUNDTRACK_CATALOG_RELEASE_TAG, "-R", REPO],
  true,
);
if (!releaseExists) {
  run([
    "release",
    "create",
    SOUNDTRACK_CATALOG_RELEASE_TAG,
    "-R",
    REPO,
    "--title",
    "Soundtrack catalog v1",
    "--notes",
    "Looped excerpts for the optional reading soundtrack catalog. Public domain, CC0, and CC BY instrumental recordings; attribution and source links are in assets/soundtrack/README.md and catalog.json.",
  ]);
}
run([
  "release",
  "upload",
  SOUNDTRACK_CATALOG_RELEASE_TAG,
  "-R",
  REPO,
  "--clobber",
  ...uploadFiles,
]);
const releaseAssets = JSON.parse(
  ghOutput([
    "release",
    "view",
    SOUNDTRACK_CATALOG_RELEASE_TAG,
    "-R",
    REPO,
    "--json",
    "assets",
  ]),
).assets as Array<{ name: string }>;
for (const asset of releaseAssets) {
  if (expectedAssets.has(asset.name)) continue;
  console.log(`Removing stale release asset: ${asset.name}`);
  run([
    "release",
    "delete-asset",
    SOUNDTRACK_CATALOG_RELEASE_TAG,
    asset.name,
    "-R",
    REPO,
    "--yes",
  ]);
}
console.log("Upload complete.");
