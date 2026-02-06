#!/usr/bin/env node
"use strict";

const { execSync } = require("child_process");

function run() {
  const out = execSync("az account list -o json", { encoding: "utf8" });
  const data = JSON.parse(out);
  console.log(JSON.stringify(data, null, 2));
}

run();
