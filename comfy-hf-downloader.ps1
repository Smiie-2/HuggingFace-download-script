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

# Test execution
$config = Get-Config
Write-Host "Config loaded successfully. Models Path: $($config.ModelsPath)"
