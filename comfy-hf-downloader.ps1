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

# Dry Run Test
# $config = Get-Config
$files = Get-RepoFiles -RepoId "nunchaku-ai/nunchaku-z-image-turbo"
$files | ConvertTo-Json

