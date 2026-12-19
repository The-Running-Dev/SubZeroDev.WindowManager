param([Parameter(Mandatory)]$Context)
$ErrorActionPreference = 'Stop'
# Delivered only to the checkpoint-restored VM by the shared runner.
# Installs one public test certificate, never a private key or production trust.
$system = Get-CimInstance Win32_ComputerSystem
if (-not $system.HypervisorPresent -or ($system.Manufacturer + ' ' + $system.Model) -notmatch 'Microsoft Corporation.*Virtual Machine|VMware|VirtualBox|QEMU|KVM|Parallels') {
    throw 'Notification test trust is restricted to the disposable VM.'
}
$expanded = Join-Path $Context.OutputPath 'bundle'
Expand-Archive -LiteralPath (Join-Path $Context.PackagesDirectory 'bundle\bundle.zip') -DestinationPath $expanded
$file = Join-Path $expanded 'tools\notification-fixture\acceptance.cer'
$certificate = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $file
if ($certificate.HasPrivateKey -or $certificate.Subject -ne 'CN=SubZeroDev') { throw 'Unexpected notification fixture certificate.' }
Import-Certificate -FilePath $file -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Select-Object Subject,Thumbprint,NotAfter |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'trusted-fixture.json') -Encoding UTF8
