#!/usr/bin/env node
"use strict";

const { execSync } = require("child_process");

const EXECUTE = process.argv.includes("--execute");

function isDoNotDelete(tags) {
  if (!tags || typeof tags.DoNotDelete === "undefined") return false;
  const v = tags.DoNotDelete;
  return v === true || (typeof v === "string" && v.toLowerCase() === "true");
}

function isDaily(tags) {
  if (!tags) return false;
  const v = tags.Retention;
  return v === "daily" || (typeof v === "string" && v.toLowerCase() === "daily");
}

function hasNoTags(tags) {
  return !tags || Object.keys(tags).length === 0;
}

function run() {
  const out = execSync("az resource list -o json", { encoding: "utf8" });
  const resources = JSON.parse(out);

  const toDelete = resources.filter(
    (r) => !isDoNotDelete(r.tags) && (isDaily(r.tags) || hasNoTags(r.tags))
  );

  const result = {
    dryRun: !EXECUTE,
    wouldDeleteCount: toDelete.length,
    deleted: [],
    errors: [],
  };

  if (toDelete.length === 0) {
    console.log(JSON.stringify(result, null, 2));
    return;
  }

  for (const r of toDelete) {
    const summary = {
      id: r.id,
      name: r.name,
      type: r.type,
      resourceGroup: r.resourceGroup,
    };
    if (EXECUTE) {
      try {
        execSync(`az resource delete --ids "${r.id}" --no-wait`, {
          encoding: "utf8",
          stdio: "pipe",
        });
        result.deleted.push(summary);
      } catch (err) {
        result.errors.push({
          ...summary,
          message: err.message || String(err),
        });
      }
    } else {
      result.deleted.push(summary);
    }
  }

  console.log(JSON.stringify(result, null, 2));
}

run();
