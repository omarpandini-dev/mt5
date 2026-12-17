[CmdletBinding()]
param([ValidateSet('Clear','BTG','Ambos')][string]$Terminal = 'Ambos')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = '0.01.1'
$logs = Join-Path $root ('logs\' + $version)
$installs = [ordered]@{
    Clear = 'C:\Program Files\Clear Investimentos MT5 Terminal\MetaEditor64.exe'
    BTG = 'C:\Program Files\Banco BTG Pactual MetaTrader 5\MetaEditor64.exe'
}
$sources = @(
    'diagnostics\WDO_IFP_Symbol_Diagnostic.mq5'
    'diagnostics\WDO_IFP_History_Diagnostic.mq5'
    'diagnostics\WDO_IFP_Realtime_Diagnostic.mq5'
    'tests\IFP_DeterministicTests.mq5'
)
$stage = Join-Path ([IO.Path]::GetTempPath()) ('ifp-build-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $stage, $logs -Force)
foreach ($folder in @('diagnostics','include','tests')) {
    $destination = Join-Path $stage $folder
    [void](New-Item -ItemType Directory -Path $destination)
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root $folder) -File) {
        if ($file.Extension -in '.mq5','.mqh') {
            Copy-Item -LiteralPath $file.FullName -Destination $destination
        }
    }
}
$receipt = @()
$clean = $true
try {
    foreach ($name in $installs.Keys) {
        if ($Terminal -ne 'Ambos' -and $name -ne $Terminal) { continue }
        $editor = Get-Item -LiteralPath $installs[$name]
        $key = $name.ToLowerInvariant()
        $buildFolder = Join-Path $logs ('build-' + $key)
        [void](New-Item -ItemType Directory -Path $buildFolder -Force)
        foreach ($source in $sources) {
            $file = Join-Path $stage $source
            $program = [IO.Path]::GetFileNameWithoutExtension($source)
            $log = Join-Path $logs ($key + '-' + $program + '.log')
            $exe = [IO.Path]::ChangeExtension($file,'.ex5')
            $temporaryLog = Join-Path $stage ($key + '-' + $program + '.log')
            $arguments = ('/compile:"{0}" /log:"{1}"' -f $file,$temporaryLog)
            $process = Start-Process -FilePath $editor.FullName -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait
            $result = 'Sem log, codigo do processo ' + $process.ExitCode
            if (Test-Path -LiteralPath $temporaryLog) {
                $rawLog = Get-Content -LiteralPath $temporaryLog -Raw
                $rawLog.Replace($stage + '\','') | Set-Content -LiteralPath $log -Encoding UTF8
                $match = [regex]::Match($rawLog,'(?m)^Result:.*')
                if ($match.Success) { $result = $match.Value.Trim() }
            }
            $ok = $result -match '^Result: 0 errors, 0 warnings' -and (Test-Path -LiteralPath $exe)
            $hash = 'NA'
            if ($ok) {
                $target = Join-Path $buildFolder ($program + '.ex5')
                Copy-Item -LiteralPath $exe -Destination $target
                $hash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
                Remove-Item -LiteralPath $exe
            } else {
                $clean = $false
            }
            $receipt += [pscustomobject]@{
                terminal = $name
                versao_ifp = $version
                versao_metaeditor = $editor.VersionInfo.FileVersion
                metaeditor = $editor.FullName
                arquivo = $source
                aprovado = $ok
                resultado = $result
                log = Split-Path $log -Leaf
                sha256_ex5 = $hash
            }
            Write-Host "$name $program $result"
        }
    }
    $receipt | Export-Csv -LiteralPath (Join-Path $logs ('compilacao-' + $Terminal.ToLowerInvariant() + '.csv')) -Delimiter ';' -NoTypeInformation -Encoding UTF8
    if (-not $clean) { throw 'Consulte os logs. Ha programas sem compilacao limpa.' }
}
finally {
    $resolved = (Resolve-Path -LiteralPath $stage).Path
    if ($resolved -eq $stage -and (Split-Path $resolved -Leaf) -match '^ifp-build-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}

