#!/usr/bin/env node
"use strict";

const { execSync } = require("child_process");
const path = require("path");
const fs = require("fs");

const defaults = {
  resourceGroup: "azurequery-rg",
  automationAccount: "azurequery-automation",
  location: "eastus",
  runbookName: "Delete-DailyResources",
  scheduleName: "DailyDelete",
};

function parseArgs() {
  const out = { ...defaults };
  const args = process.argv.slice(2);
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--resource-group" && args[i + 1]) out.resourceGroup = args[++i];
    else if (args[i] === "--automation-account" && args[i + 1]) out.automationAccount = args[++i];
    else if (args[i] === "--location" && args[i + 1]) out.location = args[++i];
    else if (args[i] === "--runbook-name" && args[i + 1]) out.runbookName = args[++i];
    else if (args[i] === "--schedule-name" && args[i + 1]) out.scheduleName = args[++i];
    else if (args[i] === "--skip-schedule") out.skipSchedule = true;
  }
  return out;
}

function run(cmd, opts = {}) {
  return execSync(cmd, { encoding: "utf8", stdio: opts.silent ? "pipe" : "inherit", ...opts });
}

function runJson(cmd) {
  return JSON.parse(run(cmd, { silent: true }));
}

function main() {
  const opts = parseArgs();
  const runbookPath = path.resolve(__dirname, "runbook-delete-daily-resources.ps1");
  if (!fs.existsSync(runbookPath)) {
    console.error("Runbook file not found:", runbookPath);
    process.exit(1);
  }

  const result = { resourceGroup: opts.resourceGroup, automationAccount: opts.automationAccount, runbookName: opts.runbookName, steps: [] };

  try {
    run(`az group create --name "${opts.resourceGroup}" --location "${opts.location}" -o none`);
    result.steps.push("Resource group created or already exists");

    run(`az automation account create --resource-group "${opts.resourceGroup}" --name "${opts.automationAccount}" --location "${opts.location}" -o none`);
    result.steps.push("Automation account created or already exists");

    try {
      run(`az automation runbook create --resource-group "${opts.resourceGroup}" --automation-account-name "${opts.automationAccount}" --name "${opts.runbookName}" --type PowerShell --location "${opts.location}" -o none`);
      result.steps.push("Runbook created");
    } catch (e) {
      if (!/already exists|Conflict/.test(String(e))) throw e;
      result.steps.push("Runbook already exists, updating content");
    }

    const contentPath = runbookPath.replace(/\\/g, "/");
    run(`az automation runbook replace-content --resource-group "${opts.resourceGroup}" --automation-account-name "${opts.automationAccount}" --name "${opts.runbookName}" --content @"${contentPath}"`, { stdio: "pipe" });
    result.steps.push("Runbook content replaced");

    run(`az automation runbook publish --resource-group "${opts.resourceGroup}" --automation-account-name "${opts.automationAccount}" --name "${opts.runbookName}" -o none`);
    result.steps.push("Runbook published");

    if (!opts.skipSchedule) {
      const startTime = new Date();
      startTime.setDate(startTime.getDate() + 1);
      startTime.setHours(2, 0, 0, 0);
      const startStr = startTime.toISOString().slice(0, 19);
      try {
        run(`az automation schedule create --resource-group "${opts.resourceGroup}" --automation-account-name "${opts.automationAccount}" --name "${opts.scheduleName}" --frequency Day --interval 1 --start-time "${startStr}" -o none`);
        result.steps.push("Schedule created");
        run(`az automation job schedule create --resource-group "${opts.resourceGroup}" --automation-account-name "${opts.automationAccount}" --runbook-name "${opts.runbookName}" --schedule-name "${opts.scheduleName}" -o none`);
        result.steps.push("Schedule linked to runbook");
      } catch (scheduleErr) {
        result.scheduleNote = "Create schedule in Azure Portal: Automation account → Schedules → Add schedule (daily), then link to runbook " + opts.runbookName;
        result.steps.push("Schedule step skipped (see scheduleNote)");
      }
    }
  } catch (err) {
    result.error = err.message || String(err);
  }

  console.log(JSON.stringify(result, null, 2));
}

main();
