param(
   [Parameter(Mandatory = $true)]
   [string]$RetroArchDirectory
)

$ErrorActionPreference = 'Stop'
$sourceDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
$retroArchDirectory = (Resolve-Path -LiteralPath $RetroArchDirectory).Path
$retroArchExecutable = Join-Path $retroArchDirectory 'retroarch.exe'
$retroArchConfig = Join-Path $retroArchDirectory 'retroarch.cfg'
$shaderPassDirectory = Join-Path $retroArchDirectory 'shaders\shaders_slang\phosphor-line v2.0\passes'
$shaderPresetDirectory = Join-Path $retroArchDirectory 'shaders'
$globalPresetDirectory = Join-Path $retroArchDirectory 'config'
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'

if (-not (Test-Path -LiteralPath $retroArchExecutable)) {
   throw "retroarch.exe was not found in $retroArchDirectory"
}

if (-not (Test-Path -LiteralPath $retroArchConfig)) {
   throw "retroarch.cfg was not found in $retroArchDirectory"
}

New-Item -ItemType Directory -Path $shaderPassDirectory -Force | Out-Null
New-Item -ItemType Directory -Path $shaderPresetDirectory -Force | Out-Null
New-Item -ItemType Directory -Path $globalPresetDirectory -Force | Out-Null

Copy-Item -LiteralPath $retroArchConfig -Destination "$retroArchConfig.$timestamp.bak"
Copy-Item -LiteralPath (Join-Path $sourceDirectory 'frame-interpolation-60.slang') -Destination (Join-Path $shaderPassDirectory 'frame-interpolation-60.slang') -Force
Copy-Item -LiteralPath (Join-Path $sourceDirectory 'CRT 01 - 60 FPS.slangp') -Destination (Join-Path $shaderPresetDirectory 'CRT 01 - 60 FPS.slangp') -Force

$globalPreset = Join-Path $globalPresetDirectory 'global.slangp'
if (Test-Path -LiteralPath $globalPreset) {
   Copy-Item -LiteralPath $globalPreset -Destination "$globalPreset.$timestamp.bak"
}
Copy-Item -LiteralPath (Join-Path $sourceDirectory 'CRT 01 - 60 FPS.slangp') -Destination $globalPreset -Force

$requiredSettings = [ordered]@{
   video_driver = 'vulkan'
   video_vsync = 'true'
   video_refresh_rate = '60.000000'
   video_swap_interval = '1'
   video_black_frame_insertion = '0'
   video_shader_subframes = '2'
   video_scan_subframes = 'false'
   video_shader_enable = 'true'
}

$configLines = [System.Collections.Generic.List[string]]::new()
Get-Content -LiteralPath $retroArchConfig | ForEach-Object { [void]$configLines.Add($_) }

foreach ($setting in $requiredSettings.GetEnumerator()) {
   $replacement = '{0} = "{1}"' -f $setting.Key, $setting.Value
   $matched = $false
   for ($index = 0; $index -lt $configLines.Count; $index++) {
      if ($configLines[$index] -match ('^\s*' + [regex]::Escape($setting.Key) + '\s*=')) {
         $configLines[$index] = $replacement
         $matched = $true
         break
      }
   }
   if (-not $matched) {
      [void]$configLines.Add($replacement)
   }
}

Set-Content -LiteralPath $retroArchConfig -Value $configLines -Encoding UTF8
Write-Output "Installed Vulkan 60 FPS frame interpolation into $retroArchDirectory"
