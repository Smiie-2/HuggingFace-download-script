param(
    [Parameter(Mandatory = $true)]
    [string]$RepoId
)

function Get-Config {
    $configDir = Join-Path $HOME ".config\comfy-hf-downloader"
    $configFile = Join-Path $configDir "config.json"
    
    if (-not (Test-Path $configFile)) {
        New-Item -ItemType Directory -Force -Path $configDir | Out-Null
        $modelsPath = Read-Host "Enter your ComfyUI Models folder path (e.g., C:\ComfyUI\models)"
        $geminiKey = Read-Host "Enter your Gemini API Key"
        
        $config = @{
            ModelsPath   = $modelsPath
            GeminiApiKey = $geminiKey
        }
        $config | ConvertTo-Json | Set-Content $configFile
    }
    
    return Get-Content $configFile | ConvertFrom-Json
}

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
            # Extract file path and size
            if ($lineStr -match "^(?<Path>.+?)\s+(?<Size>[0-9]+(?:\.[0-9]+)?[A-Za-z]*)\s*$") {
                $files += @{ Path = $matches['Path'].Trim(); Size = $matches['Size'].Trim() }
            }
        }
    }
    return $files
}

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
    try {
        $response = Invoke-RestMethod -Uri "https://generativelanguage.googleapis.com/v1beta/models/gemini-3-flash-preview:generateContent?key=$ApiKey" -Method Post -ContentType "application/json" -Body $body -ErrorAction Stop
    }
    catch {
        Write-Host "Error calling Gemini API. Please check your API key in ~/.config/comfy-hf-downloader/config.json or check your network connection." -ForegroundColor Red
        Write-Host "Error details: $_" -ForegroundColor Red
        exit 1
    }
    
    $rawResponseText = $response.candidates[0].content.parts[0].text
    # Extract JSON inside markdown blocks if present
    if ($rawResponseText -match '(?s)```json\s*\n(.*?)\n```') {
        $rawResponseText = $matches[1]
    }
    elseif ($rawResponseText -match '(?s)```\s*\n(.*?)\n```') {
        $rawResponseText = $matches[1]
    }
    
    return $rawResponseText | ConvertFrom-Json
}

# --- Main Logic ---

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
for ($i = 0; $i -lt $grouped.Count; $i++) {
    Write-Host "$($i+1). $($grouped[$i].Name) [$($grouped[$i].Group.Count) files]"
}

$catInput = Read-Host "Select categories by number (comma separated)"
if ([string]::IsNullOrWhiteSpace($catInput)) {
    Write-Host "No categories selected. Exiting." -ForegroundColor Yellow
    exit
}
$selectedIndices = $catInput -split "," | Where-Object { $_.Trim() -ne '' } | ForEach-Object { [int]$_.Trim() - 1 }

$filesToDownload = @()

foreach ($index in $selectedIndices) {
    $group = $grouped[$index]
    Write-Host "`nFiles in $($group.Name):" -ForegroundColor Yellow
    for ($j = 0; $j -lt $group.Group.Count; $j++) {
        $f = $group.Group[$j]
        Write-Host "$($j+1). $($f.Path) ($($f.Size))"
    }
    
    $fileInput = Read-Host "Select files to download (comma separated, or 'all')"
    if ([string]::IsNullOrWhiteSpace($fileInput)) {
        continue
    }
    elseif ($fileInput -eq 'all') {
        $filesToDownload += $group.Group
    }
    else {
        $fileIndices = $fileInput -split "," | Where-Object { $_.Trim() -ne '' } | ForEach-Object { [int]$_.Trim() - 1 }
        foreach ($fi in $fileIndices) {
            if ($fi -ge 0 -and $fi -lt $group.Group.Count) {
                $filesToDownload += $group.Group[$fi]
            }
        }
    }
}

foreach ($f in $filesToDownload) {
    $dest = Join-Path $config.ModelsPath $f.Category
    Write-Host "`nDownloading $($f.Path) to $dest..." -ForegroundColor Cyan
    hf download $RepoId $f.Path --local-dir $dest
}

Write-Host "All downloads complete!" -ForegroundColor Green
