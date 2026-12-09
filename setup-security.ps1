# Run from PowerShell or CMD: powershell -NoProfile -File .\setup-security.ps1
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$security = Join-Path $root 'security'
$envFile = Join-Path $root '.env'
$files = @('admin.properties','jaas.conf','kafka.keystore.p12','kafka.truststore.p12','key_creds','keystore_creds','truststore_creds')
$existing = @($files | Where-Object { Test-Path (Join-Path $security $_) })
if ((Test-Path $envFile) -or $existing.Count -gt 0) {
    throw 'Existing local security files found. Setup will not overwrite them. Use a fresh checkout to generate a new set.'
}
$keytool = (Get-Command keytool -ErrorAction Stop).Source
New-Item -ItemType Directory -Path $security -Force | Out-Null
$stage = Join-Path $security ('.setup-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
function New-Password {
    $bytes = New-Object byte[] 24
    $rng.GetBytes($bytes)
    return ([BitConverter]::ToString($bytes)).Replace('-', '').ToLowerInvariant()
}
function Write-Ascii([string]$path, [string]$value) {
    [IO.File]::WriteAllText($path, $value, [Text.Encoding]::ASCII)
}
function Invoke-Keytool([string[]]$arguments) {
    & $keytool @arguments
    if ($LASTEXITCODE -ne 0) { throw 'keytool failed; no completed configuration was installed.' }
}
$p = [ordered]@{}
try {
    foreach ($name in @('KAFKA_ADMIN_PASSWORD','SCHEMA_REGISTRY_PASSWORD','CONNECT_PASSWORD','KSQL_PASSWORD','KAFKA_UI_PASSWORD','KAFKA_EXPORTER_PASSWORD','KAFKA_KEYSTORE_PASSWORD','KAFKA_TRUSTSTORE_PASSWORD','ZOOKEEPER_SASL_PASSWORD')) {
        $p[$name] = New-Password
    }
    $ks = Join-Path $stage 'kafka.keystore.p12'
    $ts = Join-Path $stage 'kafka.truststore.p12'
    $crt = Join-Path $stage 'kafka.crt'
    Invoke-Keytool @('-genkeypair','-alias','kafka','-keyalg','RSA','-keysize','2048','-validity','365','-dname','CN=kafka','-ext','SAN=dns:kafka,dns:localhost,ip:127.0.0.1','-storetype','PKCS12','-keystore',$ks,'-storepass',$p.KAFKA_KEYSTORE_PASSWORD,'-keypass',$p.KAFKA_KEYSTORE_PASSWORD)
    Invoke-Keytool @('-exportcert','-rfc','-alias','kafka','-keystore',$ks,'-storepass',$p.KAFKA_KEYSTORE_PASSWORD,'-file',$crt)
    Invoke-Keytool @('-importcert','-noprompt','-alias','kafka','-file',$crt,'-storetype','PKCS12','-keystore',$ts,'-storepass',$p.KAFKA_TRUSTSTORE_PASSWORD)
    Write-Ascii (Join-Path $stage 'keystore_creds') $p.KAFKA_KEYSTORE_PASSWORD
    Write-Ascii (Join-Path $stage 'key_creds') $p.KAFKA_KEYSTORE_PASSWORD
    Write-Ascii (Join-Path $stage 'truststore_creds') $p.KAFKA_TRUSTSTORE_PASSWORD
    Write-Ascii (Join-Path $stage 'admin.properties') @"
security.protocol=SASL_SSL
sasl.mechanism=PLAIN
sasl.jaas.config=org.apache.kafka.common.security.plain.PlainLoginModule required username="admin" password="$($p.KAFKA_ADMIN_PASSWORD)";
ssl.truststore.location=/etc/kafka/secrets/kafka.truststore.p12
ssl.truststore.password=$($p.KAFKA_TRUSTSTORE_PASSWORD)
ssl.truststore.type=PKCS12
ssl.endpoint.identification.algorithm=https
"@
    Write-Ascii (Join-Path $stage 'jaas.conf') @"
KafkaServer {
  org.apache.kafka.common.security.plain.PlainLoginModule required
  username="admin"
  password="$($p.KAFKA_ADMIN_PASSWORD)"
  user_admin="$($p.KAFKA_ADMIN_PASSWORD)"
  user_sr="$($p.SCHEMA_REGISTRY_PASSWORD)"
  user_connect="$($p.CONNECT_PASSWORD)"
  user_ksql="$($p.KSQL_PASSWORD)"
  user_ui="$($p.KAFKA_UI_PASSWORD)"
  user_exporter="$($p.KAFKA_EXPORTER_PASSWORD)";
};
Client {
  org.apache.zookeeper.server.auth.DigestLoginModule required
  username="kafka"
  password="$($p.ZOOKEEPER_SASL_PASSWORD)";
};
Server {
  org.apache.zookeeper.server.auth.DigestLoginModule required
  user_kafka="$($p.ZOOKEEPER_SASL_PASSWORD)";
};
"@
    $lines = @($p.Keys | ForEach-Object { "$_=$($p[$_])" })
    Write-Ascii (Join-Path $stage '.env') (($lines -join "`n") + "`n")
    foreach ($file in $files) { Move-Item -LiteralPath (Join-Path $stage $file) -Destination (Join-Path $security $file) }
    # The checked-in public certificate is replaced with the new matching certificate.
    Copy-Item -LiteralPath $crt -Destination (Join-Path $security 'kafka.crt') -Force
    Move-Item -LiteralPath (Join-Path $stage '.env') -Destination $envFile
    Write-Host 'Local security files created. Keep .env and private credentials out of Git.'
} finally {
    $rng.Dispose()
    if (Test-Path $stage) {
        Get-ChildItem -LiteralPath $stage -File -Force | Remove-Item -Force
        Remove-Item -LiteralPath $stage
    }
}
