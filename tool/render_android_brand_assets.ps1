param(
    # Draw the PNG sources again from branding/simple-tv-brand.html first.
    # Needs Python (it serves the project to the browser) and Chrome.
    [switch] $RenderSources,
    [string] $Chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe',
    [int] $Port = 8731
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$resourceRoot = Join-Path $projectRoot 'android\app\src\main\res'
$brandingRoot = Join-Path $projectRoot 'branding'

# Each drawing in the brand page, the source it is saved as and the size it
# is drawn at.
$drawings = [ordered]@{
    'banner' = @('simple-tv-banner-source.png', 1280, 720)
    'icon' = @('simple-tv-icon-source.png', 768, 768)
    'icon-background' = @('simple-tv-icon-background-source.png', 768, 768)
    'icon-foreground' = @('simple-tv-icon-foreground-source.png', 768, 768)
}

function Get-Source([string] $Drawing) {
    Join-Path $brandingRoot $drawings[$Drawing][0]
}

if ($RenderSources) {
    # The page reads the painting and the font by relative address, which a
    # browser only follows for a page it was served.
    $server = Start-Process -FilePath python `
        -ArgumentList '-m', 'http.server', "$Port", '--bind', '127.0.0.1' `
        -WorkingDirectory $projectRoot -PassThru -WindowStyle Hidden
    $browserProfile = Join-Path ([IO.Path]::GetTempPath()) 'simple-tv-brand-render'
    try {
        Start-Sleep -Milliseconds 1500
        foreach ($drawing in $drawings.Keys) {
            $file, $width, $height = $drawings[$drawing]
            $destination = Join-Path $brandingRoot $file
            Remove-Item $destination -ErrorAction SilentlyContinue
            # Chrome reports its progress on stderr, which Windows
            # PowerShell would otherwise raise as an error.
            $ErrorActionPreference = 'Continue'
            & $Chrome --headless=new --disable-gpu --hide-scrollbars `
                --force-device-scale-factor=1 "--window-size=$width,$height" `
                --default-background-color=00000000 `
                --virtual-time-budget=5000 "--user-data-dir=$browserProfile" `
                "--screenshot=$destination" `
                "http://127.0.0.1:$Port/branding/simple-tv-brand.html#$drawing" `
                2>$null | Out-Null
            $ErrorActionPreference = 'Stop'
            if (-not (Test-Path $destination)) {
                throw "Chrome did not draw $drawing."
            }
        }
    } finally {
        Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
        Remove-Item $browserProfile -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Export-Png {
    param(
        [Parameter(Mandatory)] [string] $Source,
        [Parameter(Mandatory)] [string] $Destination,
        [Parameter(Mandatory)] [int] $Width,
        [Parameter(Mandatory)] [int] $Height
    )

    $sourceImage = [Drawing.Image]::FromFile($Source)
    try {
        $targetRatio = $Width / $Height
        $sourceRatio = $sourceImage.Width / $sourceImage.Height

        if ($sourceRatio -gt $targetRatio) {
            $sourceHeight = [double] $sourceImage.Height
            $sourceWidth = $sourceHeight * $targetRatio
            $sourceX = ($sourceImage.Width - $sourceWidth) / 2
            $sourceY = 0.0
        } else {
            $sourceWidth = [double] $sourceImage.Width
            $sourceHeight = $sourceWidth / $targetRatio
            $sourceX = 0.0
            $sourceY = ($sourceImage.Height - $sourceHeight) / 2
        }

        $bitmap = [Drawing.Bitmap]::new(
            $Width,
            $Height,
            [Drawing.Imaging.PixelFormat]::Format32bppArgb
        )
        try {
            $graphics = [Drawing.Graphics]::FromImage($bitmap)
            try {
                $graphics.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
                $graphics.CompositingQuality = [Drawing.Drawing2D.CompositingQuality]::HighQuality
                $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::HighQuality
                $destinationRect = [Drawing.Rectangle]::new(0, 0, $Width, $Height)
                # Clamped edges keep a downscale from pulling transparency in
                # at the borders.
                $attributes = [Drawing.Imaging.ImageAttributes]::new()
                $attributes.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
                $graphics.DrawImage(
                    $sourceImage,
                    $destinationRect,
                    [single] $sourceX,
                    [single] $sourceY,
                    [single] $sourceWidth,
                    [single] $sourceHeight,
                    [Drawing.GraphicsUnit]::Pixel,
                    $attributes
                )
                $attributes.Dispose()
            } finally {
                $graphics.Dispose()
            }

            $destinationDirectory = Split-Path -Parent $Destination
            [IO.Directory]::CreateDirectory($destinationDirectory) | Out-Null
            $bitmap.Save($Destination, [Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $bitmap.Dispose()
        }
    } finally {
        $sourceImage.Dispose()
    }
}

$banner = Get-Source 'banner'
Export-Png $banner (Join-Path $resourceRoot 'drawable\banner.png') 320 180
Export-Png $banner (Join-Path $resourceRoot 'drawable-xhdpi\banner.png') 640 360

# The one-picture icon, for launchers that do not take adaptive icons.
$legacySizes = [ordered]@{
    'mipmap-mdpi' = 48
    'mipmap-hdpi' = 72
    'mipmap-xhdpi' = 96
    'mipmap-xxhdpi' = 144
    'mipmap-xxxhdpi' = 192
}
foreach ($entry in $legacySizes.GetEnumerator()) {
    Export-Png (Get-Source 'icon') `
        (Join-Path $resourceRoot "$($entry.Key)\ic_launcher.png") `
        $entry.Value `
        $entry.Value
}

# The adaptive icon's two layers, on the 108 dp canvas.
$layerSizes = [ordered]@{
    'drawable-mdpi' = 108
    'drawable-hdpi' = 162
    'drawable-xhdpi' = 216
    'drawable-xxhdpi' = 324
    'drawable-xxxhdpi' = 432
}
foreach ($entry in $layerSizes.GetEnumerator()) {
    foreach ($layer in 'background', 'foreground') {
        Export-Png (Get-Source "icon-$layer") `
            (Join-Path $resourceRoot "$($entry.Key)\ic_launcher_$layer.png") `
            $entry.Value `
            $entry.Value
    }
}

Write-Output 'Rendered the Android banner and icon densities.'
