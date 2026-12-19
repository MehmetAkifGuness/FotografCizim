[CmdletBinding()]
param(
    [string]$DeviceId,
    [string]$ExpectedAvd,
    [string]$TestProject,
    [string]$TestApplicationId,
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [switch]$ConfirmIsolatedEmulator,
    [switch]$Run
)

function Invoke-AndroidTestCommand {
    param([string]$Executable, [string[]]$Arguments, [switch]$StreamOutput)

    if ($StreamOutput) {
        & $Executable @Arguments
    } else {
        $result = & $Executable @Arguments
    }
    if ($LASTEXITCODE -ne 0) {
        throw "$([IO.Path]::GetFileName($Executable)) failed with exit code $LASTEXITCODE."
    }
    if (!$StreamOutput) {
        return ($result -join "`n").Trim()
    }
}

function Assert-AndroidTestIdentity {
    param([string]$ProjectPath, [string]$ExpectedId)

    if (Test-Path -LiteralPath (Join-Path $ProjectPath 'android/app/build.gradle')) {
        throw 'Could not choose a single Android app Gradle configuration.'
    }
    $gradle = Get-Content -LiteralPath (Join-Path $ProjectPath 'android/app/build.gradle.kts') -Raw
    foreach ($setting in @('namespace', 'applicationId')) {
        # Count matches even in comments because Flutter's fallback scans raw Gradle text.
        $matchesInFile = [regex]::Matches($gradle, "\b$setting\s*=?\s*['`"]([^'`"\r\n]+)['`"]")
        $escapedId = [regex]::Escape($ExpectedId)
        $literal = "(?m)^[ `t]*$setting[ `t]*=[ `t]*`"$escapedId`"[ `t]*\r?$"
        if ($matchesInFile.Count -ne 1 -or $gradle -cnotmatch $literal) {
            throw "Test $setting must be one literal declaration matching $ExpectedId."
        }
    }
    $fallbackNamespace = [regex]::Match($gradle, 'android \{[\s\S]+namespace\s*=?\s*[''"](.+)[''"]')
    if (!$fallbackNamespace.Success -or $fallbackNamespace.Groups[1].Value -cne $ExpectedId) {
        throw 'Flutter could not resolve the expected test namespace from the Gradle configuration.'
    }

    [xml]$manifest = Get-Content -LiteralPath (Join-Path $ProjectPath 'android/app/src/main/AndroidManifest.xml') -Raw
    if ($manifest.DocumentElement.Name -cne 'manifest') {
        throw 'Could not verify the Android manifest.'
    }
    $manifestPackage = $manifest.DocumentElement.GetAttribute('package')
    if ($manifest.DocumentElement.HasAttribute('package') -and $manifestPackage -cne $ExpectedId) {
        throw 'The manifest package can override the verified namespace fallback.'
    }
}

function Invoke-AndroidIntegration {
    param(
        [string]$DeviceId,
        [string]$ExpectedAvd,
        [string]$TestProject,
        [string]$TestApplicationId,
        [string]$AndroidSdk = $env:ANDROID_HOME,
        [switch]$ConfirmIsolatedEmulator,
        [switch]$Run
    )

    $ErrorActionPreference = 'Stop'
    if ($DeviceId -cnotmatch '\Aemulator-[0-9]+\z') {
        throw 'Supply one explicit Android emulator serial such as emulator-5554.'
    }
    if ([string]::IsNullOrWhiteSpace($ExpectedAvd)) {
        throw 'Supply the exact expected AVD name.'
    }
    if (!$ConfirmIsolatedEmulator) {
        throw 'Confirm that the AVD is isolated and contains no personal data.'
    }
    if ($TestApplicationId -cnotmatch '\A[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+\z' -or
        $TestApplicationId -eq 'com.example.fotograf_cizim') {
        throw 'Use a dedicated test applicationId distinct from com.example.fotograf_cizim.'
    }
    if ([string]::IsNullOrWhiteSpace($TestProject)) {
        throw 'Supply the separate test checkout path.'
    }
    $project = (Resolve-Path -LiteralPath $TestProject).ProviderPath
    $source = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).ProviderPath
    if ($project.TrimEnd('\', '/') -eq $source.TrimEnd('\', '/')) {
        throw 'The runner must receive a separate test checkout.'
    }

    $apkRelativePath = 'build/app/outputs/flutter-apk/app-debug.apk'
    $apkPath = Join-Path $project $apkRelativePath
    if (!(Test-Path -LiteralPath $apkPath -PathType Leaf)) {
        throw 'The prebuilt debug APK is missing.'
    }
    Assert-AndroidTestIdentity -ProjectPath $project -ExpectedId $TestApplicationId

    $target = 'integration_test/opencv_bridge_test.dart'
    $driver = 'test_driver/opencv_bridge_driver.dart'
    foreach ($file in @($target, $driver)) {
        if (!(Test-Path -LiteralPath (Join-Path $project $file) -PathType Leaf)) {
            throw "The test checkout is missing $file."
        }
    }

    if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
        $AndroidSdk = $env:ANDROID_SDK_ROOT
        if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
            $AndroidSdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk'
        }
    }
    $adb = Join-Path $AndroidSdk 'platform-tools/adb.exe'
    $tools = Get-ChildItem -LiteralPath (Join-Path $AndroidSdk 'build-tools') -Directory |
        Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
        Sort-Object { [version]$_.Name } -Descending
    $aapt = $tools | ForEach-Object { Join-Path $_.FullName 'aapt.exe' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (!(Test-Path -LiteralPath $adb -PathType Leaf) -or !$aapt) {
        throw 'Android SDK platform-tools and stable build-tools with aapt are required.'
    }

    # Keep the inspected APK immutable until the device command finishes on Windows.
    $apk = [IO.File]::Open($apkPath, 'Open', 'Read', 'Read')
    try {
        $badging = Invoke-AndroidTestCommand $aapt @('dump', 'badging', $apkPath)
        $packages = [regex]::Matches($badging, "(?m)^package: name='([^']+)'")
        if ($packages.Count -ne 1 -or $packages[0].Groups[1].Value -cne $TestApplicationId) {
            throw "The APK applicationId does not match $TestApplicationId."
        }
        if ($badging -cnotmatch '(?m)^application-debuggable\r?$') {
            throw 'The checked APK must be debuggable.'
        }

        $device = @('-s', $DeviceId)
        if ((Invoke-AndroidTestCommand $adb ($device + 'get-state')) -cne 'device' -or
            (Invoke-AndroidTestCommand $adb ($device + @('shell', 'getprop', 'ro.kernel.qemu'))) -cne '1') {
            throw 'The selected target could not be verified as a connected Android emulator.'
        }
        $avd = Invoke-AndroidTestCommand $adb ($device + @('emu', 'avd', 'name'))
        if ($avd -cnotmatch ('\A' + [regex]::Escape($ExpectedAvd) + '(?:\r?\n){1,2}OK\z')) {
            throw 'The emulator does not report the expected AVD name.'
        }
        $user = Invoke-AndroidTestCommand $adb ($device + @('shell', 'am', 'get-current-user'))
        if ($user -cnotmatch '\A[0-9]+\z') {
            throw 'Could not verify the emulator Android user.'
        }
        $installed = Invoke-AndroidTestCommand $adb ($device + @('shell', 'pm', 'list', 'packages',
            '-u', '--user', $user, $TestApplicationId))
        # Flutter may uninstall a package after an install failure if that ID already exists.
        foreach ($line in ($installed -split '\r?\n')) {
            if (!$line) { continue }
            if ($line -cnotmatch '\Apackage:[A-Za-z0-9_.]+\z') {
                throw 'Could not verify the list of packages on the AVD.'
            }
            if ($line -ceq "package:$TestApplicationId") {
                throw 'The test applicationId must be unused on this AVD. Choose a fresh test ID or AVD.'
            }
        }

        if (!$Run) {
            Write-Output "Preflight passed for $DeviceId ($ExpectedAvd), Android user $user, APK $TestApplicationId."
            return
        }

        Push-Location -LiteralPath $project
        try {
            Invoke-AndroidTestCommand 'flutter' @('drive', '--debug', '--no-pub', '-d', $DeviceId,
                '--device-user', $user, '--target', $target, '--driver', $driver,
                '--use-application-binary', $apkRelativePath, '--keep-app-running') -StreamOutput
        } finally {
            Pop-Location
        }
    } finally {
        $apk.Dispose()
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    Invoke-AndroidIntegration @PSBoundParameters
}
