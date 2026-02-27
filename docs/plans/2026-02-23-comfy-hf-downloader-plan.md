# ComfyUI HF Downloader Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build a PowerShell interactive CLI script that pulls files from HuggingFace, categorizes them using Gemini, and downloads them straight to ComfyUI models folder.

**Architecture:** A monolithic `.ps1` script with modular functions for configuration loading, CLI output parsing, Gemini API interaction, and interactive shell choices.

**Tech Stack:** PowerShell 7.x (or 5.1), `Invoke-RestMethod` (for Gemini), `huggingface-cli`.

---

### Task 1: Scaffolding and Configuration Management

**Files:**
- Create: `comfy-hf-downloader.ps1`

**Step 1: Write configuration loading logic**
Write the function `Get-Config` that checks `~/.config/comfy-hf-downloader/config.json`. If it doesn't exist, prompt the user for `ModelsPath` and `GeminiApiKey`, and save it.

```powershell
function Get-Config {
    $configDir = Join-Path $HOME ".config\comfy-hf-downloader"
    $configFile = Join-Path $configDir "config.json"
    
    if (-not (Test-Path $configFile)) {
        New-Item -ItemType Directory -Force -Path $configDir | Out-Null
        $modelsPath = Read-Host "Enter your ComfyUI Models folder path (e.g., C:\ComfyUI\models)"
        $geminiKey = Read-Host "Enter your Gemini API Key"
        
        $config = @{
            ModelsPath = $modelsPath
            GeminiApiKey = $geminiKey
        }
        $config | ConvertTo-Json | Set-Content $configFile
    }
    
    return Get-Content $configFile | ConvertFrom-Json
}
```

**Step 2: Test configuration logic execution**
Run: `.\comfy-hf-downloader.ps1` after putting `Get-Config` and a simple print at the end.
Expected: Prompts for input and creates config file.

**Step 3: Commit**
```bash
git add comfy-hf-downloader.ps1
git commit -m "feat: add initial configuration management"
```

---

### Task 2: Fetching available files with hf CLI

**Files:**
- Modify: `comfy-hf-downloader.ps1`

**Step 1: Write function to parse `hf download --dry-run`**
We need to extract lines containing file paths and sizes. The output format generally lists files under a header `File` and `Bytes to download`.

```powershell
function Get-RepoFiles {
    param([string]$RepoId)
    
    Write-Host "Fetching file list for $RepoId (this takes a few seconds)..." -ForegroundColor Cyan
    # Run the dry run command. We use 2>&1 to catch stderr if huggingface-cli prints info there.
    $output = hf download --dry-run $RepoId 2>&1
    
    $files = @()
    $parsing = $false
    
    foreach ($line in $output) {
        $lineStr = $line.ToString()
        if ($lineStr -match "^-{10,}") {
            $parsing = $true
            continue
        }
        if ($lineStr -match "^Download complete:" -or $lineStr -match "^\[dry-run\]") {
            if ($parsing) { $parsing = $false }
            continue
        }
        
        if ($parsing -and -not [string]::IsNullOrWhiteSpace($lineStr)) {
            # Extract file path and size (Assuming space separated at the end)
            if ($lineStr -match "^(.+?)\s+(\d+(\.\d+)?[KMG]?)$") {
                $files += @{ Path = $matches[1].Trim(); Size = $matches[2].Trim() }
            }
        }
    }
    return $files
}
```

**Step 2: Dry Run Test**
Run: Add `$files = Get-RepoFiles "nunchaku-ai/nunchaku-z-image-turbo"; $files | ConvertTo-Json` to the bottom of the script.
Expected: A valid JSON output showing file paths and sizes.

**Step 3: Commit**
```bash
git add comfy-hf-downloader.ps1
git commit -m "feat: parse huggingface-cli dry-run output"
```

---

### Task 3: Gemini API Integration for Categorization

**Files:**
- Modify: `comfy-hf-downloader.ps1`

**Step 1: Write Gemini categorization prompt logic**

```powershell
function Get-FileCategories {
    param([array]$Files, [string]$ApiKey)
    
    $fileListJson = $Files | ConvertTo-Json
    
    $prompt = @"
You are an expert in ComfyUI. Given this JSON list of files from a HuggingFace repository, categorize each file into its appropriate ComfyUI folder.
Standard folders: checkpoints, loras, controlnet, vae, unet, diffusion_models, clip, clip_vision, embeddings.
If a file shouldn't be downloaded (like README, .gitattributes, images), categorize it as 'ignore'.
Respond ONLY with a valid JSON array of objects, with properties 'Path', 'Size', and 'Category'.
Files:
$fileListJson
"@

    $body = @{
        contents = @(
            @{ parts = @( @{ text = $prompt } ) }
        )
    } | ConvertTo-Json -Depth 10

    Write-Host "Asking Gemini to categorize files..." -ForegroundColor Cyan
    $response = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=$ApiKey" -Method Post -ContentType "application/json" -Body $body
    
    $rawResponseText = $response.candidates[0].content.parts[0].text
    # Extract JSON inside markdown blocks if present
    if ($rawResponseText -match "(?s)```json\n(.*?)\n```") {
        $rawResponseText = $matches[1]
    }
    
    return $rawResponseText | ConvertFrom-Json
}
```

**Step 2: Test API call**
Run script with valid key and real repo.
Expected: Outputs JSON with standard ComfyUI categories.

**Step 3: Commit**
```bash
git add comfy-hf-downloader.ps1
git commit -m "feat: integrate Gemini API for file categorization"
```

---

### Task 4: Interactive Prompts & Download Loop

**Files:**
- Modify: `comfy-hf-downloader.ps1`

**Step 1: Write interactive CLI logic and wrap it together**

```powershell
param(
    [Parameter(Mandatory=$true)]
    [string]$RepoId
)

$config = Get-Config
$files = Get-RepoFiles -RepoId $RepoId
if ($files.Count -eq 0) {
    Write-Host "No files found." -ForegroundColor Red
    exit
}

$categorized = Get-FileCategories -Files $files -ApiKey $config.GeminiApiKey

# Group by category
$grouped = $categorized | Group-Object -Property Category

Write-Host "`nAvailable Categories:" -ForegroundColor Yellow
for ($i=0; $i -lt $grouped.Count; $i++) {
    Write-Host "$($i+1). $($grouped[$i].Name) [$($grouped[$i].Group.Count) files]"
}

$catInput = Read-Host "Select categories by number (comma separated)"
$selectedIndices = $catInput -split "," | ForEach-Object { [int]$_.Trim() - 1 }

$filesToDownload = @()

foreach ($index in $selectedIndices) {
    $group = $grouped[$index]
    Write-Host "`nFiles in $($group.Name):" -ForegroundColor Yellow
    for ($j=0; $j -lt $group.Group.Count; $j++) {
        $f = $group.Group[$j]
        Write-Host "$($j+1). $($f.Path) ($($f.Size))"
    }
    
    $fileInput = Read-Host "Select files to download (comma separated, or 'all')"
    if ($fileInput -eq 'all') {
        $filesToDownload += $group.Group
    } else {
        $fileIndices = $fileInput -split "," | ForEach-Object { [int]$_.Trim() - 1 }
        foreach ($fi in $fileIndices) {
            $filesToDownload += $group.Group[$fi]
        }
    }
}

foreach ($f in $filesToDownload) {
    $dest = Join-Path $config.ModelsPath $f.Category
    Write-Host "`nDownloading $($f.Path) to $dest..." -ForegroundColor Cyan
    hf download $RepoId $f.Path --local-dir $dest
}

Write-Host "All downloads complete!" -ForegroundColor Green
```

**Step 2: Test full cycle interactively**
Run: `.\comfy-hf-downloader.ps1 "nunchaku-ai/nunchaku-z-image-turbo"`
Expected: Complete interactive run resulting in file downloads.

**Step 3: Commit**
```bash
git add comfy-hf-downloader.ps1
git commit -m "feat: complete interactive CLI and download loop"
```
