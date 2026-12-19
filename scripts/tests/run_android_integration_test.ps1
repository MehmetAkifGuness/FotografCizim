$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../run_android_integration.ps1')

$root = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ("android-test-safety-" + [guid]::NewGuid()))).FullName
try {
    $project = Join-Path $root 'checkout'
    $sdk = Join-Path $root 'sdk'
    $apk = Join-Path $project 'build/app/outputs/flutter-apk/app-debug.apk'
    $gradle = Join-Path $project 'android/app/build.gradle.kts'
    $manifest = Join-Path $project 'android/app/src/main/AndroidManifest.xml'
    $production = 'com.example.fotograf_cizim'
    $testId = "$production.integrationtest"

    foreach ($file in @($apk, $manifest, (Join-Path $sdk 'platform-tools/adb.exe'),
        (Join-Path $sdk 'build-tools/36.1.0/aapt.exe'),
        (Join-Path $project 'integration_test/opencv_bridge_test.dart'),
        (Join-Path $project 'test_driver/opencv_bridge_driver.dart'))) {
        New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force | Out-Null
        New-Item -ItemType File -Path $file -Force | Out-Null
    }
    $script:options = @{
        DeviceId = 'emulator-5554'
        ExpectedAvd = 'Isolated_Test'
        TestProject = $project
        TestApplicationId = $testId
        AndroidSdk = $sdk
        ConfirmIsolatedEmulator = $true
    }

    function Reset-Fixture {
        Set-Content -LiteralPath $gradle @"
android {
    namespace = "$testId"
    defaultConfig {
        applicationId = "$testId"
    }
}
"@
        Set-Content -LiteralPath $manifest '<manifest />'
        Set-Content -LiteralPath $apk 'fake file for command adapter tests'
        $script:apkId = $testId
        $script:debuggable = $true
        $script:emulatorProperty = '1'
        $script:avd = "Isolated_Test`r`nOK"
        $script:installed = ''
        $script:calls = [Collections.Generic.List[object]]::new()
        $script:drives = [Collections.Generic.List[object]]::new()
    }

    function Invoke-AndroidTestCommand {
        param([string]$Executable, [string[]]$Arguments, [switch]$StreamOutput)
        $name = [IO.Path]::GetFileName($Executable)
        $script:calls.Add($name)
        switch ($name) {
            'aapt.exe' {
                $marks = "package: name='$script:apkId' versionCode='1'"
                if ($script:debuggable) { $marks += "`napplication-debuggable" }
                return $marks
            }
            'adb.exe' {
                if ($Arguments[0] -cne '-s' -or $Arguments[1] -cne 'emulator-5554') {
                    throw 'Unexpected fake ADB target.'
                }
                switch ($Arguments[2..($Arguments.Length - 1)] -join ' ') {
                    'get-state' { return 'device' }
                    'shell getprop ro.kernel.qemu' { return $script:emulatorProperty }
                    'emu avd name' { return $script:avd }
                    'shell am get-current-user' { return '0' }
                    "shell pm list packages -u --user 0 $testId" { return $script:installed }
                    default { throw 'Unexpected fake ADB command.' }
                }
            }
            'flutter' {
                if (!$StreamOutput) { throw 'The drive command must stream output.' }
                if ((Get-Location).ProviderPath -ne $project) { throw 'Unexpected drive working directory.' }
                $script:drives.Add($Arguments)
            }
            default { throw "Unexpected command $name." }
        }
    }

    function Assert-Rejected {
        param([string]$Description, [string]$Message, [scriptblock]$Arrange)
        Reset-Fixture
        $parameters = $script:options.Clone()
        & $Arrange $parameters
        # Even an explicit run must fail before dispatching a command that can install an app.
        $parameters.Run = $true
        $failure = $null
        try { Invoke-AndroidIntegration @parameters | Out-Null } catch { $failure = $_ }
        if (!$failure -or $failure.Exception.Message -notlike "*$Message*" -or $script:drives.Count) {
            throw "$Description did not fail safely. Error: $failure"
        }
        Write-Output "PASS $Description"
    }

    Assert-Rejected 'physical serial' 'explicit Android emulator serial' { param($p) $p.DeviceId = 'physical-usb' }
    Assert-Rejected 'missing serial' 'explicit Android emulator serial' { param($p) $p.DeviceId = '' }
    Assert-Rejected 'emulator-like serial without emulator property' 'connected Android emulator' {
        $script:emulatorProperty = '0'
    }
    Assert-Rejected 'wrong AVD' 'expected AVD name' { $script:avd = "Other`nOK" }
    Assert-Rejected 'missing APK' 'prebuilt debug APK is missing' {
        param($p) $p.TestProject = $root
    }
    Assert-Rejected 'production requested ID' 'dedicated test applicationId' {
        param($p) $p.TestApplicationId = $production
    }
    Assert-Rejected 'production APK ID' 'APK applicationId' { $script:apkId = $production }
    Assert-Rejected 'production source applicationId' 'Test applicationId' {
        (Get-Content -LiteralPath $gradle -Raw).Replace("applicationId = `"$testId`"", "applicationId = `"$production`"") |
            Set-Content -LiteralPath $gradle
    }
    Assert-Rejected 'production namespace' 'Test namespace' {
        (Get-Content -LiteralPath $gradle -Raw).Replace("namespace = `"$testId`"", "namespace = `"$production`"") |
            Set-Content -LiteralPath $gradle
    }
    Assert-Rejected 'manifest production fallback' 'manifest package' {
        Set-Content -LiteralPath $manifest "<manifest package=`"$production`" />"
    }
    Assert-Rejected 'no isolation confirmation' 'contains no personal data' {
        param($p) $p.ConfirmIsolatedEmulator = $false
    }
    Assert-Rejected 'non-debuggable APK' 'must be debuggable' { $script:debuggable = $false }
    Assert-Rejected 'test package already installed' 'must be unused' { $script:installed = "package:$testId" }
    Assert-Rejected 'unexpected package query output' 'verify the list of packages' { $script:installed = 'Error' }

    Reset-Fixture
    $parameters = $script:options.Clone()
    $result = Invoke-AndroidIntegration @parameters
    if ($result -notlike 'Preflight passed*' -or $script:drives.Count -or $script:calls.Count -ne 6) {
        throw 'Preflight must use read-only checks and must not invoke Flutter.'
    }
    Write-Output 'PASS valid preflight only'

    $script:avd = "Isolated_Test`n`nOK"
    $result = Invoke-AndroidIntegration @parameters
    if ($result -notlike 'Preflight passed*' -or $script:drives.Count) {
        throw 'An empty line before the emulator console OK must preserve preflight.'
    }
    Write-Output 'PASS emulator console permits one blank line before OK'

    $script:installed = "package:$testId.sibling"
    $result = Invoke-AndroidIntegration @parameters
    if ($result -notlike 'Preflight passed*' -or $script:drives.Count) {
        throw 'A different package sharing the test ID prefix must not block preflight.'
    }
    Write-Output 'PASS similarly named packages are left alone'

    $parameters.Run = $true
    Invoke-AndroidIntegration @parameters
    $expected = @('drive', '--debug', '--no-pub', '-d', 'emulator-5554', '--device-user', '0',
        '--target', 'integration_test/opencv_bridge_test.dart', '--driver', 'test_driver/opencv_bridge_driver.dart',
        '--use-application-binary', 'build/app/outputs/flutter-apk/app-debug.apk', '--keep-app-running')
    $separator = [char]0
    if ($script:drives.Count -ne 1 -or ($script:drives[0] -join $separator) -cne ($expected -join $separator)) {
        throw 'Expected one explicitly targeted drive of the checked APK without cleanup.'
    }
    Write-Output 'PASS explicitly requested run dispatches only the checked APK'
} finally {
    $temp = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).ProviderPath.TrimEnd('\', '/')
    $resolved = (Resolve-Path -LiteralPath $root).ProviderPath
    if ((Split-Path -Parent $resolved).TrimEnd('\', '/') -eq $temp -and
        (Split-Path -Leaf $resolved) -like 'android-test-safety-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
