#!/usr/bin/env node
"use strict";

const { execSync } = require("child_process");

function isDoNotDelete(tags) {
  if (!tags || typeof tags.DoNotDelete === "undefined") return false;
  const v = tags.DoNotDelete;
  return v === true || (typeof v === "string" && v.toLowerCase() === "true");
}

function run() {
  const out = execSync("az resource list -o json", { encoding: "utf8" });
  const resources = JSON.parse(out);

  const withTags = [];
  const withoutTags = [];
  let ignored = 0;

  for (const r of resources) {
    if (isDoNotDelete(r.tags)) {
      ignored++;
      continue;
    }
    const tags = r.tags;
    const item = {
      id: r.id,
      name: r.name,
      type: r.type,
      resourceGroup: r.resourceGroup,
      location: r.location,
    };
    if (tags && Object.keys(tags).length > 0) {
      item.tags = tags;
      withTags.push(item);
    } else {
      withoutTags.push(item);
    }
  }

  const result = {
    counts: {
      total: resources.length,
      ignoredDoNotDelete: ignored,
      withTags: withTags.length,
      withoutTags: withoutTags.length,
    },
    taggedItems: withTags,
    untaggedItems: withoutTags,
  };

  console.log(JSON.stringify(result, null, 2));
}

run();
