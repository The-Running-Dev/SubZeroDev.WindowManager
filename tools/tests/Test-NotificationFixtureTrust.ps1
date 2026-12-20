$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-trust-' + [guid]::NewGuid().ToString('N'))
$packages = Join-Path $scratch 'packages/bundle'
$output = Join-Path $scratch 'evidence'
foreach ($directory in $packages,$output) { [IO.Directory]::CreateDirectory($directory) | Out-Null }
$rsa = [Security.Cryptography.RSA]::Create(2048)
try {
    $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=SubZeroDev', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $certificate = $request.CreateSelfSigned([DateTimeOffset]::UtcNow.AddMinutes(-1), [DateTimeOffset]::UtcNow.AddDays(1))
    try { $bytes = $certificate.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert) }
    finally { $certificate.Dispose() }
} finally { $rsa.Dispose() }
$zip = [IO.Compression.ZipFile]::Open((Join-Path $packages 'bundle.zip'), [IO.Compression.ZipArchiveMode]::Create)
try {
    $entry = $zip.CreateEntry('tools/notification-fixture/acceptance.cer')
    $stream = $entry.Open()
    try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
    $entry = $zip.CreateEntry('app/not-evidence.bin')
    $stream = $entry.Open()
    try { $payload = New-Object byte[] 2097152; $stream.Write($payload, 0, $payload.Length) } finally { $stream.Dispose() }
} finally { $zip.Dispose() }
$trustState = [pscustomobject]@{ Imports=0 }
function Get-CimInstance { param($ClassName) [pscustomobject]@{ HypervisorPresent=$true; Manufacturer='Microsoft Corporation'; Model='Virtual Machine' } }
function Import-Certificate {
    param($FilePath,$CertStoreLocation)
    if ($CertStoreLocation -ne 'Cert:\LocalMachine\TrustedPeople') { throw 'Unexpected trust destination.' }
    $trustState.Imports++
    $public = [Security.Cryptography.X509Certificates.X509Certificate2]::new($FilePath)
    try {
        if ($public.HasPrivateKey -or $public.Subject -ne 'CN=SubZeroDev') { throw 'Unexpected public fixture.' }
        [pscustomobject]@{ Subject=$public.Subject; Thumbprint=$public.Thumbprint; NotAfter=$public.NotAfter }
    } finally { $public.Dispose() }
}
& (Join-Path (Split-Path $PSScriptRoot -Parent) 'automation/notification-trust.ps1') -Context ([pscustomobject]@{
    OutputPath=$output; PackagesDirectory=(Split-Path $packages -Parent)
})
if ($trustState.Imports -ne 1 -or -not (Test-Path (Join-Path $output 'trusted-fixture.json'))) { throw 'Public fixture trust was not recorded.' }
if (@(Get-ChildItem $output -Recurse -File | Where-Object Extension -notin '.cer','.json').Count) {
    throw 'Application payload was expanded into evidence; only the public certificate and trust receipt belong there.'
}
'PASS: notification trust extracts only its public certificate and retains its trust receipt without copying application payload into evidence.'
