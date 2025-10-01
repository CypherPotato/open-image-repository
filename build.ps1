$scriptRoot = Get-Location
Write-Host "Starting image processing in folder: $($scriptRoot.Path)" -ForegroundColor Cyan

if (-not (Get-Command cwebp -ErrorAction SilentlyContinue)) {
    Write-Host "ERROR: The 'cwebp' command was not found." -ForegroundColor Red
    Write-Host "Please add 'cwebp.exe' to your system PATH or place it in the same folder as this script." -ForegroundColor Yellow
    exit
}

Write-Host "`n--- STEP 1: Converting images to WebP ---" -ForegroundColor Green

$imageTypes = @("*.jpg", "*.jpeg", "*.png")
$imagesToConvert = Get-ChildItem -Path $scriptRoot -Include $imageTypes -Recurse -File

if ($imagesToConvert.Count -eq 0) {
    Write-Host "No images (.jpg, .jpeg, .png) found for conversion." -ForegroundColor Yellow
} else {
    foreach ($image in $imagesToConvert) {
        $originalPath = $image.FullName
        $newPath = [System.IO.Path]::ChangeExtension($originalPath, ".webp")
        
        Write-Host "Converting: $($image.Name) ..."
        
        & cwebp -q 80 $originalPath -o $newPath
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  -> Success! Removing original." -ForegroundColor Gray
            Remove-Item -Path $originalPath -Force
        } else {
            Write-Host "  -> ERROR converting file: $($image.Name)" -ForegroundColor Red
        }
    }
}
Write-Host "Step 1 complete." -ForegroundColor Green

Write-Host "`n--- STEP 2: Renaming .webp files (Counter restarting per folder) ---" -ForegroundColor Green

$allWebpFiles = Get-ChildItem -Path $scriptRoot -Filter "*.webp" -Recurse -File

if ($allWebpFiles.Count -eq 0) {
    Write-Host "No .webp files found to rename." -ForegroundColor Yellow
} else {
    Write-Host "Pass 1: Renaming to temporary unique names..."
    foreach ($file in $allWebpFiles) {
        try {
            $tempName = "temp_$(New-Guid).webp"
            Rename-Item -Path $file.FullName -NewName $tempName -ErrorAction Stop
        } catch {
            Write-Host "  -> ERROR renaming $($file.FullName) to a temporary name: $_" -ForegroundColor Red
        }
    }
    Write-Host "Pass 1 complete."

    Write-Host "Pass 2: Renaming temporary files with folder-specific counters..."
    
    $allDirectories = @(Get-Item -Path $scriptRoot) + (Get-ChildItem -Path $scriptRoot -Directory -Recurse) | Sort-Object FullName
    
    foreach ($dir in $allDirectories) {
        # Reinicia o contador para cada diretório.
        $folderCounter = 1 
        
        $tempFilesInDir = Get-ChildItem -Path $dir.FullName -Filter "temp_*.webp" -File

        if ($tempFilesInDir) {
            Write-Host "Processing folder: $($dir.FullName)" -ForegroundColor Cyan
            
            $sortedTempFilesInDir = $tempFilesInDir | Sort-Object CreationTime

            foreach ($file in $sortedTempFilesInDir) {
                $newName = "$($folderCounter).webp"
                Write-Host "  '$($file.Name)' -> '$($newName)'"
                Rename-Item -Path $file.FullName -NewName $newName
                $folderCounter++
            }
        }
    }
}
Write-Host "Step 2 complete." -ForegroundColor Green


Write-Host "`n--- STEP 3: Generating summary file (tree.txt) ---" -ForegroundColor Green
$treeFile = Join-Path -Path $scriptRoot -ChildPath "tree.txt"

Write-Host "Created summary file: $treeFile"

$directories = @(Get-Item -Path $scriptRoot) + (Get-ChildItem -Path $scriptRoot -Directory -Recurse) | Sort-Object FullName

foreach ($dir in $directories) {
    $filesInDir = Get-ChildItem -Path $dir.FullName -Filter "*.webp" -File
    
    if ($filesInDir) {
        $numbers = $filesInDir | ForEach-Object { 
            try { [int]$_.BaseName } catch {}
        }
        
        if ($numbers) {
            $stats = $numbers | Measure-Object -Minimum -Maximum
            
            $relativePath = $dir.FullName.Replace($scriptRoot.Path, "")
            if ([string]::IsNullOrEmpty($relativePath)) {
                $relativePath = "/"
            } else {
                $relativePath = $relativePath.Replace("\", "/")
            }
            
            # Ajusta a saída para refletir que sempre começa em 1.
            $summaryLine = "`t$($relativePath) [id 1...$($stats.Maximum)]"
            Add-Content -Path $treeFile -Value $summaryLine
            Write-Host "Summary added for: $relativePath"
        }
    }
}

Write-Host "Step 3 complete." -ForegroundColor Green
Write-Host "`nProcess finished successfully! Check the 'tree.txt' file." -ForegroundColor Cyan