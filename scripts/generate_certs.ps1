<#
.SYNOPSIS
    Generates a self-signed TLS certificate and RSA private key for the Battle Royale of the Bands server.

.DESCRIPTION
    Creates certs\cert.crt (X.509 v3 PEM certificate) and certs\key.key (unencrypted RSA PKCS#1 PEM key)
    compatible with Godot 4's X509Certificate and CryptoKey loaders.
    Works out of the box on Windows PowerShell 5.1 (.NET Framework 4.7.2+) and PowerShell 7+ without OpenSSL.

.PARAMETER CommonName
    Certificate Common Name (default: localhost).

.PARAMETER DnsNames
    DNS Subject Alternative Names (default: localhost, ca.johnwesthoff.com).

.PARAMETER IpAddresses
    IP Subject Alternative Names (default: 127.0.0.1, ::1).

.PARAMETER Days
    Certificate validity in days (default: 365).

.PARAMETER KeyBits
    RSA key size in bits (default: 2048).

.PARAMETER OutDir
    Output directory (default: certs folder next to this script).

.PARAMETER Force
    Overwrite existing cert.crt and key.key without prompting.

.PARAMETER ExtraHosts
    Additional hostnames or IP addresses to include in Subject Alternative Names.

.EXAMPLE
    .\generate_certs.ps1

.EXAMPLE
    .\generate_certs.ps1 -CommonName play.example.com -Force play.example.com 203.0.113.10
#>
[CmdletBinding()]
param(
    [string]$CommonName = "localhost",
    [string[]]$DnsNames = @("localhost", "ca.johnwesthoff.com"),
    [string[]]$IpAddresses = @("127.0.0.1", "::1"),
    [int]$Days = 365,
    [int]$KeyBits = 2048,
    [string]$OutDir = "",
    [switch]$Force,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraHosts
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Ensure System.Core is loaded on Windows PowerShell 5.1 (.NET Framework 4.7.2+)
try {
    Add-Type -AssemblyName System.Core -ErrorAction SilentlyContinue
} catch {
}

if ([string]::IsNullOrWhiteSpace($CommonName)) {
    throw "CommonName cannot be empty."
}
if ($Days -lt 1) {
    throw "Days must be a positive integer."
}
if ($KeyBits -lt 2048) {
    throw "KeyBits must be at least 2048."
}

$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $scriptDir "certs"
} elseif (-not [System.IO.Path]::IsPathRooted($OutDir)) {
    $OutDir = Join-Path (Get-Location).Path $OutDir
}
$OutDir = [System.IO.Path]::GetFullPath($OutDir)

$dnsList = New-Object System.Collections.Generic.List[string]
$ipList = New-Object System.Collections.Generic.List[string]

function Add-UniqueItem {
    param(
        [System.Collections.Generic.List[string]]$List,
        [string]$Item
    )
    if (-not [string]::IsNullOrWhiteSpace($Item) -and -not $List.Contains($Item)) {
        $List.Add($Item)
    }
}

foreach ($h in $DnsNames) { Add-UniqueItem -List $dnsList -Item $h }
foreach ($ip in $IpAddresses) { Add-UniqueItem -List $ipList -Item $ip }

if ($ExtraHosts) {
    foreach ($entry in $ExtraHosts) {
        if ([string]::IsNullOrWhiteSpace($entry)) { continue }
        [System.Net.IPAddress]$parsedIp = $null
        if ([System.Net.IPAddress]::TryParse($entry, [ref]$parsedIp)) {
            Add-UniqueItem -List $ipList -Item $parsedIp.ToString()
        } else {
            Add-UniqueItem -List $dnsList -Item $entry
        }
    }
}

# Ensure Common Name is also included in SANs
[System.Net.IPAddress]$cnIp = $null
if ([System.Net.IPAddress]::TryParse($CommonName, [ref]$cnIp)) {
    Add-UniqueItem -List $ipList -Item $cnIp.ToString()
} else {
    Add-UniqueItem -List $dnsList -Item $CommonName
}

$certPath = Join-Path $OutDir "cert.crt"
$keyPath = Join-Path $OutDir "key.key"

if ((Test-Path -LiteralPath $certPath) -or (Test-Path -LiteralPath $keyPath)) {
    if (-not $Force) {
        if ([Environment]::UserInteractive) {
            $reply = Read-Host "Existing certificate files found in '$OutDir'. Overwrite? [y/N]"
            if ($reply -notmatch '^[Yy]$') {
                Write-Host "Aborted."
                exit 0
            }
        } else {
            Write-Error "Certificate files already exist in '$OutDir'. Pass -Force to overwrite."
            exit 1
        }
    }
}

function Write-DerLength {
    param(
        [System.IO.MemoryStream]$Stream,
        [int]$Length
    )
    if ($Length -lt 0x80) {
        $Stream.WriteByte([byte]$Length)
        return
    }
    $lenBytes = New-Object System.Collections.Generic.List[byte]
    $rem = $Length
    while ($rem -gt 0) {
        $lenBytes.Insert(0, [byte]($rem -band 0xFF))
        $rem = $rem -shr 8
    }
    $Stream.WriteByte([byte](0x80 -bor $lenBytes.Count))
    foreach ($b in $lenBytes) {
        $Stream.WriteByte($b)
    }
}

function Write-DerInteger {
    param(
        [System.IO.MemoryStream]$Stream,
        [byte[]]$Value
    )
    $start = 0
    while ($start -lt ($Value.Length - 1) -and $Value[$start] -eq 0) {
        $start++
    }
    $len = $Value.Length - $start
    $needsPad = ($Value[$start] -ge 0x80)
    $contentLen = $len + $(if ($needsPad) { 1 } else { 0 })

    $Stream.WriteByte([byte]0x02) # ASN.1 INTEGER tag
    Write-DerLength -Stream $Stream -Length $contentLen
    if ($needsPad) {
        $Stream.WriteByte([byte]0x00)
    }
    $Stream.Write($Value, $start, $len)
}

function Export-RsaPrivateKeyDer {
    param([System.Security.Cryptography.RSA]$Rsa)

    # Built-in fast path on PowerShell 7+ (.NET Core 3.0+)
    if ($Rsa.PSObject.Methods.Match("ExportRSAPrivateKey").Count -gt 0) {
        return ,([byte[]]$Rsa.ExportRSAPrivateKey())
    }

    # Pure .NET PKCS#1 RSAPrivateKey ASN.1 DER encoder for Windows PowerShell 5.1 (.NET Framework 4.7.2/4.8)
    $p = $Rsa.ExportParameters($true)
    $bodyStream = New-Object System.IO.MemoryStream
    try {
        Write-DerInteger -Stream $bodyStream -Value ([byte[]]@(0)) # version = 0
        Write-DerInteger -Stream $bodyStream -Value $p.Modulus
        Write-DerInteger -Stream $bodyStream -Value $p.Exponent
        Write-DerInteger -Stream $bodyStream -Value $p.D
        Write-DerInteger -Stream $bodyStream -Value $p.P
        Write-DerInteger -Stream $bodyStream -Value $p.Q
        Write-DerInteger -Stream $bodyStream -Value $p.DP
        Write-DerInteger -Stream $bodyStream -Value $p.DQ
        Write-DerInteger -Stream $bodyStream -Value $p.InverseQ
        $bodyBytes = $bodyStream.ToArray()
    } finally {
        $bodyStream.Dispose()
    }

    $seqStream = New-Object System.IO.MemoryStream
    try {
        $seqStream.WriteByte([byte]0x30) # ASN.1 SEQUENCE tag
        Write-DerLength -Stream $seqStream -Length $bodyBytes.Length
        $seqStream.Write($bodyBytes, 0, $bodyBytes.Length)
        return ,([byte[]]$seqStream.ToArray())
    } finally {
        $seqStream.Dispose()
    }
}

function ConvertTo-Pem {
    param(
        [string]$Label,
        [byte[]]$DerBytes
    )
    $b64 = [Convert]::ToBase64String($DerBytes)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("-----BEGIN $Label-----`n")
    for ($i = 0; $i -lt $b64.Length; $i += 64) {
        $chunkLen = [Math]::Min(64, $b64.Length - $i)
        [void]$sb.Append($b64.Substring($i, $chunkLen))
        [void]$sb.Append("`n")
    }
    [void]$sb.Append("-----END $Label-----`n")
    return $sb.ToString()
}

function New-RsaKey {
    param([int]$Bits)
    try {
        # PowerShell 7+ / .NET Core 2.0+
        return [System.Security.Cryptography.RSA]::Create($Bits)
    } catch {
        # Windows PowerShell 5.1 / .NET Framework 4.7.2+
        try {
            return New-Object System.Security.Cryptography.RSACng($Bits)
        } catch {
            $csp = New-Object System.Security.Cryptography.RSACryptoServiceProvider($Bits)
            $csp.PersistKeyInCsp = $false
            return $csp
        }
    }
}

$certReqType = "System.Security.Cryptography.X509Certificates.CertificateRequest" -as [type]
if ($null -eq $certReqType) {
    throw "This script requires .NET Framework 4.7.2+ (Windows 10 1803+) or PowerShell 7+."
}

$rsa = $null
$cert = $null
try {
    $rsa = New-RsaKey -Bits $KeyBits

    $subject = New-Object System.Security.Cryptography.X509Certificates.X500DistinguishedName("CN=$CommonName")
    $req = New-Object System.Security.Cryptography.X509Certificates.CertificateRequest(
        $subject,
        $rsa,
        [System.Security.Cryptography.HashAlgorithmName]::SHA256,
        [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
    )

    # X.509 v3 Extensions: end-entity TLS server certificate
    $req.CertificateExtensions.Add(
        (New-Object System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension($false, $false, 0, $true))
    )

    $keyUsageFlags = [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags](
        [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature -bor
        [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyEncipherment
    )
    $req.CertificateExtensions.Add(
        (New-Object System.Security.Cryptography.X509Certificates.X509KeyUsageExtension($keyUsageFlags, $true))
    )

    $ekuOids = New-Object System.Security.Cryptography.OidCollection
    [void]$ekuOids.Add((New-Object System.Security.Cryptography.Oid("1.3.6.1.5.5.7.3.1"))) # Server Authentication
    $req.CertificateExtensions.Add(
        (New-Object System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension($ekuOids, $false))
    )

    $sanBuilder = New-Object System.Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder
    foreach ($hostName in $dnsList) {
        $sanBuilder.AddDnsName($hostName)
    }
    foreach ($ipText in $ipList) {
        $sanBuilder.AddIpAddress([System.Net.IPAddress]::Parse($ipText))
    }
    $req.CertificateExtensions.Add($sanBuilder.Build())

    $now = [DateTimeOffset]::UtcNow
    $cert = $req.CreateSelfSigned($now.AddDays(-1), $now.AddDays($Days))

    $certDer = $cert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert)
    $keyDer = [byte[]](Export-RsaPrivateKeyDer -Rsa $rsa)

    $certPem = ConvertTo-Pem -Label "CERTIFICATE" -DerBytes $certDer
    $keyPem = ConvertTo-Pem -Label "RSA PRIVATE KEY" -DerBytes $keyDer

    if (-not (Test-Path -LiteralPath $OutDir)) {
        [void](New-Item -ItemType Directory -Path $OutDir -Force)
    }

    # Write UTF-8 without BOM (Godot/mbedTLS PEM parsers reject UTF-8 BOM)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($certPath, $certPem, $utf8NoBom)
    [System.IO.File]::WriteAllText($keyPath, $keyPem, $utf8NoBom)
} finally {
    if ($null -ne $cert) { $cert.Dispose() }
    if ($null -ne $rsa) { $rsa.Dispose() }
}

Write-Host "Generated self-signed TLS certificate for the dedicated server:"
Write-Host "  Certificate : $certPath"
Write-Host "  Private Key : $keyPath"
Write-Host "  Common Name : $CommonName"
Write-Host "  DNS SANs    : $($dnsList -join ' ')"
Write-Host "  IP SANs     : $($ipList -join ' ')"
Write-Host "  Valid For   : $Days days"
Write-Host ""
Write-Host "Note: Keep key.key private and never commit certs\ to version control."
Write-Host "      Web browser clients connecting over wss:// must accept or trust cert.crt."
