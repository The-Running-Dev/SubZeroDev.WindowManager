# Builds test-only notification identities. Only the public certificate is shipped.
# No certificate trust or consent is changed on the build machine.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$output = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
if (@(Get-ChildItem -LiteralPath $output -Force).Count) { throw 'Fixture output must be empty.' }
$probe = Join-Path $output 'probe'
dotnet publish (Join-Path $PSScriptRoot 'SubZeroDev.WindowManager.NotificationProbe') -c Release --self-contained true -o $probe
if ($LASTEXITCODE -ne 0) { throw 'Notification probe publish failed.' }
dotnet publish (Join-Path $PSScriptRoot 'SubZeroDev.WindowManager.NotificationProbe') -c Release --self-contained true -p:ApplicationManifest=app.acceptance-access.manifest -o (Join-Path $probe 'access')
if ($LASTEXITCODE -ne 0) { throw 'Notification access helper publish failed.' }
dotnet publish (Join-Path $PSScriptRoot 'WindowLifetimeProbe') -c Release --self-contained true -o (Join-Path $probe 'window-lifetimes')
if ($LASTEXITCODE -ne 0) { throw 'Window lifetime fixture publish failed.' }
dotnet publish (Join-Path $PSScriptRoot 'ShellRoleProbe') -c Release --self-contained true -o (Join-Path $probe 'shell-role')
if ($LASTEXITCODE -ne 0) { throw 'Shell-role fixture publish failed.' }
$sdk = @(Get-ChildItem "$env:USERPROFILE\.nuget\packages\microsoft.windows.sdk.buildtools" -Recurse -Filter makeappx.exe | Where-Object FullName -match '\\x64\\' | Sort-Object FullName -Descending)[0].Directory.FullName
if (-not $sdk) { throw 'Windows SDK packaging tools were not restored.' }
$temporary = Join-Path $output 'packaging'
[IO.Directory]::CreateDirectory($temporary) | Out-Null
$certificate = New-SelfSignedCertificate -Subject 'CN=SubZeroDev' -Type CodeSigningCert -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddDays(30)
try {
    Export-Certificate -Cert $certificate -FilePath (Join-Path $output 'acceptance.cer') | Out-Null
    Add-Type -AssemblyName System.Drawing
    foreach ($kind in 'probe','worker') {
        $layout = [IO.Directory]::CreateDirectory((Join-Path $temporary $kind)).FullName
        if ($kind -eq 'probe') { $manifest = [xml](Get-Content (Join-Path $PSScriptRoot 'SubZeroDev.WindowManager.NotificationProbe/Package/AppxManifest.xml') -Raw) }
        else {
            $manifest = [xml](Get-Content (Join-Path $root 'src/SubZeroDev.WindowManager.Plugins.Notifications/package/AppxManifest.xml') -Raw)
            $helperManifest = [xml](Get-Content (Join-Path $PSScriptRoot 'SubZeroDev.WindowManager.NotificationProbe/Package/AppxManifest.xml') -Raw)
            $application = $manifest.ImportNode($helperManifest.Package.Applications.Application, $true)
            $application.SetAttribute('Id', 'Access')
            $application.SetAttribute('Executable', 'acceptance-access\SubZeroDev.WindowManager.NotificationProbe.exe')
            $extensions = @($application.ChildNodes | Where-Object LocalName -eq 'Extensions')
            foreach ($extension in $extensions) { [void]$application.RemoveChild($extension) }
            [void]$manifest.Package.Applications.AppendChild($application)
        }
        $manifest.Save((Join-Path $layout 'AppxManifest.xml'))
        $bitmap = New-Object Drawing.Bitmap 150,150
        try { $bitmap.Save((Join-Path $layout 'logo.png'), [Drawing.Imaging.ImageFormat]::Png) } finally { $bitmap.Dispose() }
        $package = Join-Path $output "$kind.msix"
        & (Join-Path $sdk 'makeappx.exe') pack /o /d $layout /p $package /nv
        if ($LASTEXITCODE -ne 0) { throw "makeappx failed for $kind." }
        & (Join-Path $sdk 'signtool.exe') sign /q /fd SHA256 /s My /sha1 $certificate.Thumbprint $package
        if ($LASTEXITCODE -ne 0) { throw "signtool failed for $kind." }
    }
} finally {
    Remove-Item -LiteralPath ("Cert:\CurrentUser\My\" + $certificate.Thumbprint)
}
# Packaging inputs contain no secrets, but they are not needed in the guest.
# Keep them outside the shipped fixture directory rather than broadening its contents.
