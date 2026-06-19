<#
.SYNOPSIS
    Generic GitHub repo runner for Azure Automation.
    Clones a repository and runs a specified script from it.
    The cloned script is responsible for all application logic.

.PARAMETER GitHubRepository
    Full HTTPS URL of the GitHub repo to clone.
    Example: https://github.com/nologos/webcentral

.PARAMETER Executable
    Path to the script within the repo to run.
    Example: run.js  |  scripts/build.py  |  src/deploy.sh

.PARAMETER Branch
    Branch to clone. Defaults to "main".

.PARAMETER KeyVaultName
    Azure Key Vault containing the GitHub PAT.
    Falls back to the KEYVAULT_NAME environment variable.

.PARAMETER SecretName
    Key Vault secret name. Defaults to "github-pat".

.EXAMPLE
    GitHubRepository = https://github.com/nologos/webcentral
    Executable       = run.js
    Branch           = main
#>
param (
    [Parameter(Mandatory = $true)]
    [string] $GitHubRepository,

    [Parameter(Mandatory = $true)]
    [string] $Executable,

    [string] $Branch       = "main",
    [string] $KeyVaultName = $env:KEYVAULT_NAME,
    [string] $SecretName   = "github-pat"
)

Set-StrictMode -Version Latest
$ErrorActionPreference  = "Stop"
$ProgressPreference     = "SilentlyContinue"   # suppress Expand-Archive progress bars

function Log([string]$msg) {
    Write-Output "$(Get-Date -Format 'HH:mm:ss')  $msg"
}

Log "================================================================"
Log "  webcentral runbook starting"
Log "================================================================"
Log "  Repo       : $GitHubRepository"
Log "  Branch     : $Branch"
Log "  Executable : $Executable"
Log "  KeyVault   : $KeyVaultName"
Log "  Secret     : $SecretName"
Log "================================================================"

# ── Tool installers (direct download, no package manager) ─────────────────────

function Install-Git([string]$toolsDir) {
    if (Get-Command git -ErrorAction SilentlyContinue) {
        Log "      git : $(git --version) (already available)"
        return
    }
    Log "      Fetching latest MinGit release info..."
    $release = Invoke-RestMethod "https://api.github.com/repos/git-for-windows/git/releases/latest"
    $asset   = $release.assets | Where-Object { $_.name -match "MinGit-.*-64-bit\.zip$" } | Select-Object -First 1
    if (-not $asset) { throw "Could not locate MinGit-*-64-bit.zip in git-for-windows latest release" }
    Log "      Downloading $($asset.name)..."

    $zipFile = Join-Path $toolsDir "mingit.zip"
    $gitDir  = Join-Path $toolsDir "git"
    (New-Object System.Net.WebClient).DownloadFile($asset.browser_download_url, $zipFile)
    Expand-Archive -Path $zipFile -DestinationPath $gitDir -Force
    Remove-Item $zipFile -Force

    $env:PATH = "$gitDir\cmd;$gitDir\usr\bin;$env:PATH"
    Log "      git : $(git --version)"
}

function Install-Python([string]$toolsDir) {
    if (Get-Command python -ErrorAction SilentlyContinue) {
        Log "      python : $(python --version) (already available)"
        return
    }
    Log "      Fetching Python 3.12 embeddable package..."
    $version = "3.12.10"
    $zipUrl  = "https://www.python.org/ftp/python/$version/python-$version-embed-amd64.zip"
    $zipFile = Join-Path $toolsDir "python.zip"
    $pyDir   = Join-Path $toolsDir "python"
    Log "      Downloading python $version..."
    (New-Object System.Net.WebClient).DownloadFile($zipUrl, $zipFile)
    Expand-Archive -Path $zipFile -DestinationPath $pyDir -Force
    Remove-Item $zipFile -Force

    # Enable site-packages so pip-installed packages are importable
    $pthFile = Get-ChildItem $pyDir -Filter "*._pth" | Select-Object -First 1
    if ($pthFile) {
        (Get-Content $pthFile.FullName) -replace "#import site", "import site" |
            Set-Content $pthFile.FullName
    }

    # Bootstrap pip
    $getPipPath = Join-Path $toolsDir "get-pip.py"
    (New-Object System.Net.WebClient).DownloadFile("https://bootstrap.pypa.io/get-pip.py", $getPipPath)
    $env:PATH = "$pyDir;$env:PATH"
    python $getPipPath --no-warn-script-location --quiet
    Remove-Item $getPipPath -Force

    Log "      python : $(python --version)"
}

function Install-Node([string]$toolsDir) {
    if (Get-Command node -ErrorAction SilentlyContinue) {
        Log "      node : $(node --version) (already available)"
        Log "      npm  : $(npm --version)"
        return
    }
    Log "      Fetching Node.js LTS version..."
    $index   = Invoke-RestMethod "https://nodejs.org/dist/index.json"
    $lts     = $index | Where-Object { $_.lts } | Select-Object -First 1
    $version = $lts.version
    $zipUrl  = "https://nodejs.org/dist/$version/node-$version-win-x64.zip"
    Log "      Downloading node $version..."

    $zipFile = Join-Path $toolsDir "node.zip"
    (New-Object System.Net.WebClient).DownloadFile($zipUrl, $zipFile)
    Expand-Archive -Path $zipFile -DestinationPath $toolsDir -Force
    Remove-Item $zipFile -Force

    # zip extracts to node-vX.Y.Z-win-x64/
    $extracted = Get-ChildItem $toolsDir -Directory | Where-Object { $_.Name -match "^node-v" } | Select-Object -First 1
    $nodeDir   = Join-Path $toolsDir "node"
    Rename-Item $extracted.FullName $nodeDir

    $env:PATH = "$nodeDir;$env:PATH"
    Log "      node : $(node --version)"
    Log "      npm  : $(npm --version)"
}

# ── 1. Authenticate via Managed Identity ─────────────────────────────────────
Log "[1/7] Authenticating with Managed Identity..."
try {
    Connect-AzAccount -Identity | Out-Null
    Log "      OK — connected"
} catch {
    Log "      FAILED: $_"
    throw
}

# ── 2. Fetch GitHub PAT from Key Vault ───────────────────────────────────────
Log "[2/7] Fetching token from Key Vault '$KeyVaultName' (secret: '$SecretName')..."
if (-not $KeyVaultName) { throw "KeyVaultName is required (param or KEYVAULT_NAME env var)" }
try {
    $token = Get-AzKeyVaultSecret -VaultName $KeyVaultName -Name $SecretName -AsPlainText
    if (-not $token) { throw "Secret value is null or empty" }
    Log "      OK — token retrieved (length: $($token.Length) chars)"
} catch {
    Log "      FAILED: $_"
    throw
}

# ── 3. Install prerequisites ──────────────────────────────────────────────────
Log "[3/7] Installing prerequisites..."
$ext      = [System.IO.Path]::GetExtension($Executable).ToLower()
$toolsDir = Join-Path ([System.IO.Path]::GetTempPath()) "azauto-tools"
New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
Log "      Tools dir  : $toolsDir"
Log "      Script type: $ext"

# git is always needed — run.js uses it to clone sources and push the dest repo
Install-Git $toolsDir

switch ($ext) {
    ".js" { Install-Node $toolsDir }
    ".py" { Install-Python $toolsDir }
    ".sh" {
        if (-not (Get-Command bash -ErrorAction SilentlyContinue)) {
            throw "bash not found. Run on a Linux Hybrid Runbook Worker for .sh scripts."
        }
        Log "      bash : $(bash --version | Select-Object -First 1)"
    }
}
Log "      Prerequisites ready"

# ── 4. Download the repository via GitHub API ─────────────────────────────────
Log "[4/7] Downloading repository..."
$workDir    = Join-Path ([System.IO.Path]::GetTempPath()) "azauto-$(New-Guid)"
$zipFile    = "$workDir.zip"
$extractDir = "$workDir-extract"
New-Item -ItemType Directory -Path $workDir -Force | Out-Null
Log "      Workspace : $workDir"

$repoPath = $GitHubRepository.TrimEnd("/") -replace "\.git$","" -replace "^https://github\.com/",""
$zipUrl   = "https://api.github.com/repos/$repoPath/zipball/$Branch"
Log "      GET $zipUrl"

try {
    $http = [System.Net.Http.HttpClient]::new()
    $http.DefaultRequestHeaders.Add("Authorization", "token $token")
    $http.DefaultRequestHeaders.Add("User-Agent",    "webcentral-runbook")
    $http.DefaultRequestHeaders.Add("Accept",        "application/vnd.github+json")
    $bytes = $http.GetByteArrayAsync($zipUrl).GetAwaiter().GetResult()
    $http.Dispose()
    [System.IO.File]::WriteAllBytes($zipFile, $bytes)
    $sizeMB = [math]::Round(([System.IO.FileInfo]$zipFile).Length / 1MB, 2)
    Log "      Downloaded ${sizeMB} MB"

    Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
    $topLevel = Get-ChildItem $extractDir | Select-Object -First 1
    if (-not $topLevel) { throw "Zip archive appears to be empty" }
    Log "      Top-level folder: $($topLevel.Name)"
    Copy-Item "$($topLevel.FullName)\*" -Destination $workDir -Recurse -Force

    $fileCount = (Get-ChildItem $workDir -Recurse -File).Count
    Log "      OK — $fileCount files in workspace"
} catch {
    Log "      FAILED: $_"
    throw
} finally {
    Remove-Item $zipFile    -Force          -ErrorAction SilentlyContinue
    Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue
}

# ── 5. Locate the executable ──────────────────────────────────────────────────
Log "[5/7] Locating executable '$Executable'..."
$scriptPath = Join-Path $workDir $Executable

if (-not (Test-Path $scriptPath)) {
    Log "      FAILED — file not found. Workspace root contents:"
    Get-ChildItem $workDir | ForEach-Object { Log "        $($_.Name)" }
    throw "Executable not found in repo at path: $Executable"
}
Log "      OK — $scriptPath"

# ── 5b. Install Python dependencies if requirements.txt present ───────────────
if ($ext -eq ".py") {
    $reqFile = Join-Path $workDir "requirements.txt"
    if (Test-Path $reqFile) {
        Log "[5b/7] Installing Python dependencies..."
        python -m pip install -r $reqFile --quiet --no-warn-script-location
        if ($LASTEXITCODE -ne 0) { throw "pip install failed (exit $LASTEXITCODE)" }
        Log "      OK — dependencies installed"
    } else {
        Log "[5b/7] No requirements.txt — skipping pip install"
    }
}

# ── 6. Run the script ─────────────────────────────────────────────────────────
Log "[6/7] Running script..."
$env:GITHUB_TOKEN = $token

Log "      ---- script output begins ----"
switch ($ext) {
    ".ps1" {
        Log "      Executor : PowerShell $($PSVersionTable.PSVersion)"
        & $scriptPath
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
    }
    ".js" {
        node $scriptPath
        if ($LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
    }
    ".py" {
        python $scriptPath
        if ($LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
    }
    ".sh" {
        bash $scriptPath
        if ($LASTEXITCODE -ne 0) { throw "$Executable exited with code $LASTEXITCODE" }
    }
    default {
        throw "Unsupported script type '$ext'. Supported: .ps1  .js  .py  .sh"
    }
}
Log "      ---- script output ends ----"
Log "      OK — script completed (exit 0)"

# ── 7. Cleanup ────────────────────────────────────────────────────────────────
Log "[7/7] Cleaning up..."
Remove-Item $workDir  -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item $toolsDir -Recurse -Force -ErrorAction SilentlyContinue
if (Test-Path $workDir) {
    Log "      WARNING — workspace could not be fully removed"
} else {
    Log "      OK — workspace removed"
}

Log "================================================================"
Log "  Runbook complete"
Log "================================================================"
