$__extractedFunctionName = 'gnet'
$__extractedCommandName = 'gnet'
$__extractedScriptPath = $PSCommandPath
$__extractedArgs = @($args)
if ($__extractedArgs -contains '-SelfTest') {
    [pscustomobject]@{
        Function = $__extractedFunctionName
        Command = $__extractedCommandName
        Script = $__extractedScriptPath
        Exists = [bool](Test-Path -LiteralPath $__extractedScriptPath)
        Mode = 'SelfTest'
    } | ConvertTo-Json -Compress
    return
}

function gnet {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Write-Host "SKIP gnet: winget not found" -ForegroundColor Red; return }
    Write-Host "`n=== Step 1: Removing old/EOL .NET versions (3.1, 5, 2.x, 3.0) ===" -ForegroundColor Yellow;
    Write-Host "  Installing .NET Uninstall Tool..." -ForegroundColor Gray;
    winget install Microsoft.DotNet.UninstallTool --silent --accept-source-agreements --accept-package-agreements 2>$null;
    $uninstallTool = Get-Command dotnet-core-uninstall -ErrorAction SilentlyContinue;
    if ($uninstallTool) {
        Write-Host "  Removing old SDKs below 6.0..." -ForegroundColor Gray;
        dotnet-core-uninstall remove --all-below 6.0 --sdk --yes --force 2>$null;
        Write-Host "  Removing old runtimes below 6.0..." -ForegroundColor Gray;
        dotnet-core-uninstall remove --all-below 6.0 --runtime --yes --force 2>$null;
        dotnet-core-uninstall remove --all-below 6.0 --aspnet-runtime --yes --force 2>$null;
        dotnet-core-uninstall remove --all-below 6.0 --hosting-bundle --yes --force 2>$null
    } else {
        Write-Host "  Uninstall tool not found, skipping cleanup. Run as admin if needed." -ForegroundColor DarkYellow
    };

    Write-Host "`n=== Step 1b: Cleaning broken VC++ MSI entries (pre-2010 only) ===" -ForegroundColor Yellow;
    Get-Package -Name "Microsoft Visual C++*" -ErrorAction SilentlyContinue | Where-Object { $_.Version -lt '10.0' } | ForEach-Object {
        Write-Host "  Removing orphaned: $($_.Name)" -ForegroundColor Gray;
        $_ | Uninstall-Package -Force -ErrorAction SilentlyContinue
    };

    Write-Host "`n=== Step 2: Installing .NET SDKs, Desktop Runtimes & ASP.NET Core (6-10 + Preview) ===" -ForegroundColor Cyan;
    foreach ($v in @('6','7','8','9','10','Preview')) {
        $sdk = if ($v -eq 'Preview') { 'Microsoft.DotNet.SDK.Preview' } else { "Microsoft.DotNet.SDK.$v" };
        $desktop = if ($v -eq 'Preview') { 'Microsoft.DotNet.DesktopRuntime.Preview' } else { "Microsoft.DotNet.DesktopRuntime.$v" };
        $aspnet = if ($v -eq 'Preview') { 'Microsoft.DotNet.AspNetCore.Preview' } else { "Microsoft.DotNet.AspNetCore.$v" };
        Write-Host "  Installing .NET $v..." -ForegroundColor Green;
        winget install $sdk --silent --force --accept-source-agreements --accept-package-agreements;
        winget install $desktop --silent --force --accept-source-agreements --accept-package-agreements;
        winget install $aspnet --silent --force --accept-source-agreements --accept-package-agreements
    };

    Write-Host "`n=== Step 3: Installing Visual C++ Redistributables (2005-2022, x86+x64) ===" -ForegroundColor Cyan;
    foreach ($year in @('2005','2008','2010','2012','2013','2015+')) {
        foreach ($arch in @('x86','x64')) {
            Write-Host "  Installing VC++ $year $arch..." -ForegroundColor Green;
            winget install "Microsoft.VCRedist.$year.$arch" --silent --force --accept-source-agreements --accept-package-agreements
        }
    };

    Write-Host "`n=== Step 3b: Ensuring VC++ 2012 registry keys (Driver Booster fix) ===" -ForegroundColor Yellow;
    $regKey64 = 'HKLM:\SOFTWARE\Microsoft\VisualStudio\11.0\VC\Runtimes\x64';
    New-Item -Path $regKey64 -Force | Out-Null;
    Set-ItemProperty -Path $regKey64 -Name 'Installed' -Value 1 -Type DWord;
    Set-ItemProperty -Path $regKey64 -Name 'Version' -Value 'v11.0.61030.00' -Type String;
    Set-ItemProperty -Path $regKey64 -Name 'Major' -Value 11 -Type DWord;
    Set-ItemProperty -Path $regKey64 -Name 'Minor' -Value 0 -Type DWord;
    Set-ItemProperty -Path $regKey64 -Name 'Bld' -Value 61030 -Type DWord;
    Set-ItemProperty -Path $regKey64 -Name 'Rbld' -Value 0 -Type DWord;
    Write-Host "  VC++ 2012 x64 VC\Runtimes key set." -ForegroundColor Green;
    $regKey86 = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\VisualStudio\11.0\VC\Runtimes\x86';
    New-Item -Path $regKey86 -Force | Out-Null;
    Set-ItemProperty -Path $regKey86 -Name 'Installed' -Value 1 -Type DWord;
    Set-ItemProperty -Path $regKey86 -Name 'Version' -Value 'v11.0.61030.00' -Type String;
    Set-ItemProperty -Path $regKey86 -Name 'Major' -Value 11 -Type DWord;
    Set-ItemProperty -Path $regKey86 -Name 'Minor' -Value 0 -Type DWord;
    Set-ItemProperty -Path $regKey86 -Name 'Bld' -Value 61030 -Type DWord;
    Set-ItemProperty -Path $regKey86 -Name 'Rbld' -Value 0 -Type DWord;
    Write-Host "  VC++ 2012 x86 VC\Runtimes key set." -ForegroundColor Green;
    Write-Host "  Copying VC++ 2012 x64 Uninstall entry to 64-bit registry..." -ForegroundColor Green;
    reg copy 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{ca67548a-5ebe-413a-b50c-4b9ceb6d66c6}' 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{ca67548a-5ebe-413a-b50c-4b9ceb6d66c6}' /s /f 2>$null;
    Write-Host "  VC++ 2012 x64 Uninstall entry set." -ForegroundColor Green;
    $cachePath = 'C:\ProgramData\Package Cache\{ca67548a-5ebe-413a-b50c-4b9ceb6d66c6}';
    $cacheExe = "$cachePath\vcredist_x64.exe";
    if (-not (Test-Path $cacheExe)) {
        Write-Host "  Package Cache missing, downloading vcredist_x64.exe..." -ForegroundColor Yellow;
        New-Item -Path $cachePath -ItemType Directory -Force | Out-Null;
        Invoke-WebRequest -Uri 'https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x64.exe' -OutFile $cacheExe -UseBasicParsing;
        Start-Process -FilePath $cacheExe -ArgumentList '/repair','/quiet','/norestart' -Wait;
        Write-Host "  VC++ 2012 x64 repaired from fresh download." -ForegroundColor Green
    } else {
        Write-Host "  VC++ 2012 x64 Package Cache OK." -ForegroundColor Green
    };

    Write-Host "`n=== Step 4: Installing DirectX End-User Runtime ===" -ForegroundColor Cyan;
    winget install Microsoft.DirectX --silent --force --accept-source-agreements --accept-package-agreements;

    Write-Host "`n=== Done! All runtimes installed. ===" -ForegroundColor Green
}

& $__extractedCommandName @__extractedArgs