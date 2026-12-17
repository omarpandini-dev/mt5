[CmdletBinding()]
param(
    [ValidateSet('Clear','BTG','Ambos')][string]$Terminal = 'Ambos',
    [string]$ClearDados,
    [string]$BTGDados,
    [switch]$Atualizar
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = '0.01.1'
$release = Join-Path $root ('logs\' + $version)
$origins = [ordered]@{
    Clear = 'C:\Program Files\Clear Investimentos MT5 Terminal'
    BTG = 'C:\Program Files\Banco BTG Pactual MetaTrader 5'
}
$provided = @{ Clear = $ClearDados; BTG = $BTGDados }
$programs = [ordered]@{
    'WDO_IFP_Symbol_Diagnostic.ex5' = 'Scripts\WDO_IFP'
    'WDO_IFP_History_Diagnostic.ex5' = 'Scripts\WDO_IFP'
    'IFP_DeterministicTests.ex5' = 'Scripts\WDO_IFP'
    'WDO_IFP_Realtime_Diagnostic.ex5' = 'Experts\WDO_IFP'
}
$receipt = foreach ($name in $origins.Keys) {
    if ($Terminal -ne 'Ambos' -and $name -ne $Terminal) { continue }
    $data = $provided[$name]
    if (-not $data) {
        $found = @(Get-ChildItem -LiteralPath (Join-Path $env:APPDATA 'MetaQuotes\Terminal') -Directory |
            Where-Object {
                $originFile = Join-Path $_.FullName 'origin.txt'
                (Test-Path -LiteralPath $originFile -PathType Leaf) -and
                    ((Get-Content -LiteralPath $originFile -Raw).Trim() -eq $origins[$name])
            })
        if ($found.Count -ne 1) { throw "Indique o diretorio de dados de $name encontrado no menu Arquivo." }
        $data = $found[0].FullName
    }
    $mql5 = (Resolve-Path -LiteralPath (Join-Path $data 'MQL5')).Path
    $official = $origins[$name]
    $actualOrigin = Join-Path $data 'origin.txt'
    if ((Test-Path -LiteralPath $actualOrigin -PathType Leaf) -and
        ((Get-Content -LiteralPath $actualOrigin -Raw).Trim() -ne $official)) {
        throw "A origem do diretorio $data diverge da instalacao $name."
    }
    $key = $name.ToLowerInvariant()
    $buildFolder = Join-Path $release ('build-' + $key)
    $receipts = @(Get-ChildItem -LiteralPath $release -File -Filter 'compilacao-*.csv' |
        ForEach-Object { Import-Csv -LiteralPath $_.FullName -Delimiter ';' } |
        Where-Object { $_.terminal -eq $name -and $_.versao_ifp -eq $version -and $_.aprovado -eq 'True' })
    foreach ($program in $programs.Keys) {
        $source = Join-Path $buildFolder $program
        $sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
        $expectedSource = [IO.Path]::ChangeExtension($program,'.mq5')
        if (-not ($receipts | Where-Object { (Split-Path $_.arquivo -Leaf) -eq $expectedSource -and $_.sha256_ex5 -eq $sourceHash })) {
            throw "Compilacao da versao $version sem recibo valido para $name e $program."
        }
        $folder = Join-Path $mql5 $programs[$program]
        $destination = Join-Path $folder $program
        $backup = ''
        $previousHash = ''
        if (Test-Path -LiteralPath $destination -PathType Leaf) {
            $previousHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
        }
        if ($previousHash -ne $sourceHash) {
            if ($previousHash -and -not $Atualizar) {
                throw "Arquivo diferente ja existente em $destination. Use -Atualizar para preservar o anterior e instalar $version."
            }
            [void](New-Item -ItemType Directory -Path $folder -Force)
            $stage = Join-Path $folder ('.ifp-' + [Guid]::NewGuid().ToString('N') + '.tmp')
            $swapBackup = $stage + '.bak'
            try {
                [IO.File]::Copy($source,$stage,$false)
                if ((Get-FileHash -LiteralPath $stage -Algorithm SHA256).Hash -ne $sourceHash) {
                    throw "Hash divergente na preparacao de $destination."
                }
                if ($previousHash) {
                    $backupFolder = Join-Path $release ('anteriores\' + $key + '\' + $previousHash)
                    [void](New-Item -ItemType Directory -Path $backupFolder -Force)
                    $backup = Join-Path $backupFolder $program
                    if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
                        [IO.File]::Copy($destination,$backup,$false)
                    }
                    if ((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne $previousHash -or
                        (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $previousHash) {
                        throw "O binario anterior mudou durante a preparacao de $destination."
                    }
                    [IO.File]::Replace($stage,$destination,$swapBackup,$true)
                    if ((Get-FileHash -LiteralPath $swapBackup -Algorithm SHA256).Hash -ne $previousHash) {
                        throw "A versao substituida diverge da versao conferida. A copia esta em $swapBackup."
                    }
                    Remove-Item -LiteralPath $swapBackup
                } else {
                    [IO.File]::Move($stage,$destination)
                }
            } finally {
                if (Test-Path -LiteralPath $stage -PathType Leaf) { Remove-Item -LiteralPath $stage }
            }
        }
        $hash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
        if ($hash -ne $sourceHash) { throw "Hash divergente em $destination." }
        [pscustomobject]@{
            terminal=$name; versao_ifp=$version; arquivo=$program; destino=$destination; sha256=$hash
            backup=$backup; sha256_anterior=$previousHash
        }
    }
}
$receipt

