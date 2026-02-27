# ComfyUI HuggingFace Downloader

A PowerShell script to interactively download specific model files from a HuggingFace repository directly into your local ComfyUI model directories.

## Features
- **Auto-Categorization:** Uses the Gemini API to analyze files in a HuggingFace repository and automatically determine the correct ComfyUI folder (e.g., `checkpoints`, `loras`, `controlnet`, `vae`).
- **Interactive Selection:** Presents you with clean, numbered lists so you only download the exact categories and files you want (like skipping fp8 variants if you only want fp16).
- **Direct Download:** Downloads the files directly into your specified `ComfyUI\Models` folder using the native `huggingface-cli` (preserving resume and progress bar capabilities).

## Prerequisites
1. **PowerShell** (Windows PowerShell 5.1 or PowerShell 7+).
2. **huggingface-cli**: Must be installed and accessible in your system's PATH.
   ```bash
   pip install -U "huggingface_hub[cli]"
   ```
3. **Gemini API Key**: Used strictly to categorize file names into ComfyUI folder structures. You can get one for free from Google AI Studio.

## Setup & Usage

Simply run the script and provide the owner/repo ID from HuggingFace:

```powershell
.\comfy-hf-downloader.ps1 "nunchaku-ai/nunchaku-z-image-turbo"
```

### First Run Configuration
On the very first run, the script will prompt you for:
1. Your ComfyUI Models folder path (e.g., `C:\ComfyUI\models`).
2. Your Gemini API Key.

These will be saved securely to `~/.config/comfy-hf-downloader/config.json` for all future runs.

## Example Workflow
1. Run `.\comfy-hf-downloader.ps1 "black-forest-labs/FLUX.1-dev"`
2. The script lists categories (e.g., `1. checkpoints`, `2. vae`, `3. text_encoder`).
3. You type `1,3` to look inside the checkpoints and text encoders.
4. The script lists the individual safetensors files and their sizes.
5. You select exactly which files you want (or type `all`).
6. The files immediately download straight to `C:\ComfyUI\models\checkpoints` and `C:\ComfyUI\models\text_encoder`.
