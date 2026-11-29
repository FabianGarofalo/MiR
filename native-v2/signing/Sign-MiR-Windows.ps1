# MiR | Firma Authenticode de releases Windows
# Requiere certificado de Code Signing (OV/EV) real y CLAVE PRIVADA en token/HSM
# accesible al usuario que firma. No se aceptan certificados autofirmados.
# Nunca exportar clave privada a GitHub, repositorio, ZIP o archivo de log.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$PortableDirectory,
  [ValidateSet('Portable','Installer')][string]$Stage='Portable',
  [string]$InstallerPath,
  [Parameter(Mandatory=$true)][string]$CertificateThumbprint,
  [string]$TimestampUrl='http://timestamp.digicert.com',
  [string]$SignToolPath='signtool.exe'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'

function Invoke-SignTool {
  param([string[]]$Arguments)
  & $SignToolPath @Arguments
  if ($LASTEXITCODE -ne 0) { throw "Falló SignTool (código $LASTEXITCODE)." }
}
$thumbprint = ($CertificateThumbprint -replace '[^a-fA-F0-9]','').ToUpperInvariant()
if ($thumbprint -notmatch '^[0-9A-F]{40}$') { throw 'La huella del certificado debe tener 40 caracteres hexadecimales (SHA-1).' }
if (-not (Test-Path -LiteralPath $PortableDirectory -PathType Container)) { throw 'No existe la carpeta portable.' }
if ($Stage -eq 'Installer' -and (-not $InstallerPath -or -not (Test-Path -LiteralPath $InstallerPath -PathType Leaf))) { throw 'No existe el instalador.' }
if ($TimestampUrl -notmatch '^https?://') { throw 'Servidor de sellado de tiempo no válido.' }
$portable = (Resolve-Path -LiteralPath $PortableDirectory).Path
$installer = if ($InstallerPath) { (Resolve-Path -LiteralPath $InstallerPath).Path } else { $null }
$primary = Join-Path $portable 'MiR.exe'
if (-not (Test-Path -LiteralPath $primary -PathType Leaf)) { throw 'Falta MiR.exe.' }
if (-not (Test-Path -LiteralPath (Join-Path $portable 'LICENCE') -PathType Leaf)) { throw 'Falta licencia del motor.' }

# Verificar EKU de code signing, identidad del titular y validez.
$cert = Get-ChildItem Cert:\CurrentUser\My,Cert:\LocalMachine\My -ErrorAction SilentlyContinue |
  Where-Object Thumbprint -EQ $thumbprint | Select-Object -First 1
if ($null -eq $cert) { throw 'Certificado no encontrado. Usá un certificado público de firma de código instalado en Windows con acceso a token/HSM.' }
$eku = @($cert.EnhancedKeyUsageList | ForEach-Object { $_.ObjectId.Value })
if ($eku -notcontains '1.3.6.1.5.5.7.3.3') { throw 'El certificado no habilita Code Signing.' }
if (-not $cert.HasPrivateKey) { throw 'No hay acceso a clave privada protegida por token/HSM.' }
if ((Get-Date) -lt $cert.NotBefore -or (Get-Date) -ge $cert.NotAfter) { throw 'Certificado vencido o todavía no válido.' }
if ($cert.Subject -notmatch '(?i)EcoEtika') {
  throw 'El titular no contiene EcoEtika: verificar identidad antes de firmar.'
}
$signTool = Get-Command $SignToolPath -ErrorAction SilentlyContinue
if ($null -eq $signTool) { throw 'No se encontró SignTool del Windows SDK.' }

if ($Stage -eq 'Portable') {
  Write-Host 'Firmando MiR.exe con SHA-256 y sellado de tiempo RFC3161...'
  Invoke-SignTool -Arguments @('sign','/sha1',$thumbprint,'/fd','SHA256','/tr',$TimestampUrl,'/td','SHA256','/v',$primary)
  Invoke-SignTool -Arguments @('verify','/pa','/v',$primary)
  Write-Host 'Portable firmado; empaquetar con Inno Setup ANTES de firmar el instalador.'
  exit 0
}
# Installer stage: el EXE integrado debe estar firmado, de lo contrario
# el instalador podría contener código no firmado aunque el paquete sí lo esté.
Invoke-SignTool -Arguments @('verify','/pa','/v',$primary)
Write-Host 'Firmando instalador Windows con binario MiR ya firmado...'
Invoke-SignTool -Arguments @('sign','/sha1',$thumbprint,'/fd','SHA256','/tr',$TimestampUrl,'/td','SHA256','/v',$installer)
Invoke-SignTool -Arguments @('verify','/pa','/v',$installer)
$metadata = [ordered]@{
  product='MiR'
  publisher=$cert.Subject
  certificate_thumbprint=$thumbprint
  installer_sha256=(Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
  executable_sha256=(Get-FileHash -LiteralPath $primary -Algorithm SHA256).Hash
  signing_time_utc=(Get-Date).ToUniversalTime().ToString('o')
  timestamp_url=$TimestampUrl
  verification='signtool verify /pa'
}
$out = Join-Path (Split-Path $installer -Parent) 'MiR_Signed_SHA256.json'
$metadata | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $out -Encoding UTF8
Write-Host 'FIRMA COMPLETADA: Authenticode comprobada en MiR.exe y el instalador.'
Write-Host ('Manifiesto: ' + $out)
