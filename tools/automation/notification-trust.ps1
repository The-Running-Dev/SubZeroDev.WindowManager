param([Parameter(Mandatory)]$Context)
$ErrorActionPreference = 'Stop'
# Delivered only to the checkpoint-restored VM by the shared runner.
# Installs one public test certificate, never a private key or production trust.
$system = Get-CimInstance Win32_ComputerSystem
if (-not $system.HypervisorPresent -or ($system.Manufacturer + ' ' + $system.Model) -notmatch 'Microsoft Corporation.*Virtual Machine|VMware|VirtualBox|QEMU|KVM|Parallels') {
    throw 'Notification test trust is restricted to the disposable VM.'
}
# The immutable bundle is already an input. Expanding it into output duplicated
# hundreds of megabytes in evidence and could interrupt PowerShell Direct collection.
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
$file = Join-Path $Context.OutputPath 'acceptance.cer'
$archive = [IO.Compression.ZipFile]::OpenRead((Join-Path $Context.PackagesDirectory 'bundle\bundle.zip'))
try {
    $entries = @($archive.Entries | Where-Object { $_.FullName.Replace('\','/') -ceq 'tools/notification-fixture/acceptance.cer' })
    if ($entries.Count -ne 1) { throw 'Expected exactly one public notification fixture certificate.' }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], $file, $false)
} finally { $archive.Dispose() }
$certificate = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $file
if ($certificate.HasPrivateKey -or $certificate.Subject -ne 'CN=SubZeroDev') { throw 'Unexpected notification fixture certificate.' }
Import-Certificate -FilePath $file -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Select-Object Subject,Thumbprint,NotAfter |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'trusted-fixture.json') -Encoding UTF8
