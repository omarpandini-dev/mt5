[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $tempRoot ('ifp-import-' + [Guid]::NewGuid().ToString('N'))
$files = Join-Path $fixture 'Files'
$market = Join-Path $files 'WDO_IFP\mercado'
$src = Join-Path $fixture 'src'
[void](New-Item -ItemType Directory -Path $src -Force)
Copy-Item -LiteralPath (Join-Path $project 'src\Importar-Relatorios-IFP.ps1') -Destination $src
$import = Join-Path $src 'Importar-Relatorios-IFP.ps1'
$required = @('run_manifest.json','diagnostics_summary.txt','diagnostics_errors.log','symbols_inventory.csv',
              'symbol_metadata.csv','interest_rate_curve.csv','time_diagnostics.csv','asset_quality.csv')
$count = 0

function Assert([string]$Name, [bool]$Passed) {
    if (-not $Passed) { throw "REPROVADO $Name" }
    $script:count++
    Write-Host "APROVADO $Name"
}

function New-Package([string]$Relative, [string]$Schema, [string]$State, [string[]]$Names) {
    $folder = Join-Path $market $Relative
    [void](New-Item -ItemType Directory -Path $folder -Force)
    foreach ($name in $Names) {
        if ($name -eq 'run_manifest.json') { continue }
        $body = 'schema_version;run_id;legenda' + [Environment]::NewLine + $Schema + ';' +
                (Split-Path $folder -Leaf) + ';cota' + [char]0x00E7 + [char]0x00E3 + 'o'
        [IO.File]::WriteAllText((Join-Path $folder $name),$body,[Text.UTF8Encoding]::new($false))
    }
    @{
        schema_version=$Schema; run_id=(Split-Path $folder -Leaf); kind='simbolos'
        state=$State; files=$Names; relative_path=('WDO_IFP\mercado\' + $Relative)
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $folder 'run_manifest.json') -Encoding UTF8
}

try {
    $legacy = 'id_Clear_ABCD\id_Servidor_EF01\simbolos_1797534445_123_100_234_0'
    $clear = 'CLEAR-0123456789ABCDEF\20261217_190725_2222222222222222'
    $btg = 'BTG-ABCDEF0123456789\20261217_190725_2222222222222222'
    $current = 'CLEAR-0123456789ABCDEF\20261217_190725_6666666666666666'
    $running = 'CLEAR-0123456789ABCDEF\20261217_190725_3333333333333333'
    $failed = 'BTG-ABCDEF0123456789\20261217_190725_4444444444444444'
    Assert 'Pasta de mercado ausente' (@(& $import -PastaDeArquivos $files).Count -eq 0)
    New-Package $legacy '0.01' 'finalizado' @('run_manifest.json','symbols_inventory.csv')
    New-Package $clear '0.01.1' 'finalizado' $required
    New-Package $btg '0.01.1' 'finalizado' $required
    New-Package $current '0.01.2' 'finalizado' $required
    New-Package $running '0.01.1' 'em_execucao' $required
    New-Package $failed '0.01.1' 'falha_exportacao' $required
    $imported = @(& $import -PastaDeArquivos $files)
    $reports = Join-Path $fixture 'reports'
    Assert 'Estrutura legada 0.01' ($imported -ccontains (Join-Path $reports $legacy))
    Assert 'Estrutura compacta 0.01.1 e isolamento Clear/BTG' (
        $imported.Count -eq 4 -and $imported -ccontains (Join-Path $reports $clear) -and
        $imported -ccontains (Join-Path $reports $btg))
    Assert 'Estrutura e esquema 0.01.2' ($imported -ccontains (Join-Path $reports $current))
    Assert 'Execucoes ativas e falhas de exportacao excluidas' (
        -not (Test-Path -LiteralPath (Join-Path $reports $running)) -and
        -not (Test-Path -LiteralPath (Join-Path $reports $failed)))
    $relativeCsv = Join-Path $clear 'symbols_inventory.csv'
    Assert 'SHA-256 do CSV UTF-8 preservado' (
        (Get-FileHash -LiteralPath (Join-Path $reports $relativeCsv)).Hash -eq
        (Get-FileHash -LiteralPath (Join-Path $market $relativeCsv)).Hash)
    Assert 'Reimportacao preserva pacotes' (@(& $import -PastaDeArquivos $files).Count -eq 0)

    $incomplete = 'CLEAR-0123456789ABCDEF\20261217_190725_5555555555555555'
    New-Package $incomplete '0.01.1' 'finalizado' ($required | Where-Object { $_ -ne 'symbol_metadata.csv' })
    $rejected = $false
    try { & $import -PastaDeArquivos $files } catch { $rejected = $_.Exception.Message -like '*symbol_metadata.csv*' }
    Assert 'Manifesto incompleto recusado antes da copia' (
        $rejected -and -not (Test-Path -LiteralPath (Join-Path $reports $incomplete)))
    Write-Host "$count verificacoes PowerShell aprovadas."
} finally {
    $resolved = (Resolve-Path -LiteralPath $fixture).Path
    if ($resolved -eq $fixture -and (Split-Path $resolved -Parent) -eq $tempRoot.TrimEnd('\') -and
        (Split-Path $resolved -Leaf) -match '^ifp-import-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
