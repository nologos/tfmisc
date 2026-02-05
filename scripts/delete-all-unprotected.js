#!/usr/bin/env node
"use strict";
//  node scripts/delete-all-unprotected.js --execute
const { execSync } = require("child_process");

const EXECUTE = process.argv.includes("--execute");

function isProtected(tags) {
  if (!tags || typeof tags.DoNotDelete === "undefined") return false;
  const v = tags.DoNotDelete;
  return v === true || v === "true" || (typeof v === "string" && v.toLowerCase() === "true");
}

function run() {
  const out = execSync("az resource list -o json", { encoding: "utf8" });
  const resources = JSON.parse(out);

  const toDelete = resources.filter((r) => !isProtected(r.tags));
  const kept = resources.filter((r) => isProtected(r.tags));

  const result = {
    dryRun: !EXECUTE,
    totalResources: resources.length,
    protectedCount: kept.length,
    deleteCount: toDelete.length,
    protected: kept.map((r) => ({ id: r.id, name: r.name, type: r.type, resourceGroup: r.resourceGroup })),
    deleted: [],
    errors: [],
  };

  if (toDelete.length === 0) {
    console.log(JSON.stringify(result, null, 2));
    return;
  }

  for (const r of toDelete) {
    const summary = { id: r.id, name: r.name, type: r.type, resourceGroup: r.resourceGroup };
    if (EXECUTE) {
      try {
        execSync(`az resource delete --ids "${r.id}" --no-wait`, { encoding: "utf8", stdio: "pipe" });
        result.deleted.push(summary);
      } catch (err) {
        result.errors.push({ ...summary, message: err.message || String(err) });
      }
    } else {
      result.deleted.push(summary);
    }
  }

  console.log(JSON.stringify(result, null, 2));
}

run();
