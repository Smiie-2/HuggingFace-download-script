# ComfyUI HuggingFace Downloader Design

## Overview
A PowerShell script that interactively helps users download specific files from a HuggingFace repository directly into the appropriate ComfyUI model folders, using the `hf` CLI tool and the Gemini API for intelligent file categorization.

## Context
Users often need to download specific model files (e.g., safetensors) from HuggingFace repositories for ComfyUI. Repositories often lack a folder structure that matches ComfyUI's model directories. This script automates the process of identifying available files, determining their correct destination in ComfyUI, and downloading them via the prompt.

## Architecture & Components

### 1. Configuration Management
- **File Location:** `~/.config/comfy-hf-downloader/config.json`
- **Stored Data:** 
  - ComfyUI Models Folder Location (e.g., `C:\ComfyUI\models`)
  - Gemini API Key
- **Behavior:** On first run (or if missing), the script will prompt the user for these values and save them to the configuration file.

### 2. Repository Data Extraction
- **Input:** HuggingFace URL or Repository ID (e.g., `nunchaku-ai/nunchaku-z-image-turbo`).
- **Execution:** Runs `hf download --dry-run <repo_id>`.
- **Parsing:** Parses the standard output table to extract a list of available file paths and their respective byte sizes.

### 3. File Categorization (Gemini API Integration)
- **Execution:** Constructs a JSON payload containing the extracted file paths and sizes.
- **Request:** Sends the payload to the Gemini API with a strict system prompt.
- **Prompt Instructions:** 
  - Categorize each file into standard ComfyUI subfolders (e.g., `checkpoints`, `loras`, `controlnet`, `vae`, `unet`, `diffusion_models`, `clip`, `clip_vision`, `embeddings`).
  - Use an `ignore` or `other` category for READMEs, gitattributes, or irrelevant files.
- **Response Handling:** Parses the JSON response received from Gemini to group the files.

### 4. Interactive Command-Line Interface
- **Category Selection:** 
  - Displays a numbered list of categories identified by Gemini (e.g., "1. diffusion_models [7 files]").
  - User selects the corresponding category numbers they are interested in.
- **File Selection:**
  - For each category chosen, displays a numbered list of individual files and their sizes.
  - User selects the specific files to download (or can specify 'all').

### 5. Download Execution
- **Command:** Iterates through the final file selections and executes:
  `hf download <repo_id> <filename> --local-dir <ComfyUI_Models_Dir>\<Category>`
- **Behavior:** Downloads files directly to the correct destinations using the native `hf` CLI, taking advantage of its built-in progress bars and download logic.

## Trade-offs & Considerations
- **Dependency:** Requires `hf` CLI and a valid Gemini API key.
- **Reliability:** Parsing `hf download --dry-run` output is slightly brittle if HuggingFace changes their CLI formatting, but provides the most accurate reflection of what the CLI can download.
- **Cost:** Uses the Gemini API, though the payload size (a list of filenames) is very cheap/lightweight.
