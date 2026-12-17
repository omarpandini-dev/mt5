[CmdletBinding()]
param([Parameter(Mandatory)][string]$PastaDeArquivos)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$market = Join-Path $PastaDeArquivos 'WDO_IFP\mercado'
if (-not (Test-Path -LiteralPath $market -PathType Container)) { return }
$reports = Join-Path $root 'reports'
$required = @{
    simbolos = @('symbols_inventory.csv','symbol_metadata.csv','interest_rate_curve.csv','time_diagnostics.csv','asset_quality.csv')
    historico = @('tick_history_quality.csv','aggression_flags.csv','interest_rate_curve.csv','time_diagnostics.csv','asset_quality.csv')
    tempo_real = @('realtime_quality.csv','book_quality.csv','aggression_flags.csv','interest_rate_curve.csv','time_diagnostics.csv','asset_quality.csv')
}

function Import-Run($run, [string]$relative, [string[]]$schema) {
    $manifestFile = Join-Path $run.FullName 'run_manifest.json'
    if (-not (Test-Path -LiteralPath $manifestFile -PathType Leaf)) { return }
    $manifest = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($manifest.state -in 'em_execucao','falha_exportacao' -or $manifest.run_id -cne $run.Name -or
        $manifest.schema_version -notin $schema -or $manifest.kind -notin $required.Keys) { return }

    if ($manifest.schema_version -in '0.01.1','0.01.2') {
        if ($manifest.relative_path -cne ('WDO_IFP\mercado\' + $relative)) {
            throw "Caminho do manifesto divergente em $($run.FullName)."
        }
        $expected = @('run_manifest.json','diagnostics_summary.txt','diagnostics_errors.log') + $required[$manifest.kind]
        foreach ($name in $expected) {
            if ($name -cnotin $manifest.files) { throw "Arquivo obrigatorio $name ausente do manifesto em $($run.FullName)." }
        }
    }
    $destination = Join-Path $reports $relative
    if (Test-Path -LiteralPath $destination) {
        Write-Verbose "Execucao ja importada $destination"
        return
    }
    foreach ($name in $manifest.files) {
        if ($name -isnot [string] -or $name -notmatch '^[A-Za-z0-9_-]+\.(csv|txt|log|json)$' -or
            -not (Test-Path -LiteralPath (Join-Path $run.FullName $name) -PathType Leaf)) {
            throw "Arquivo indicado no manifesto indisponivel ou invalido em $($run.FullName)."
        }
    }
    $parent = Split-Path $destination -Parent
    [void](New-Item -ItemType Directory -Path $parent -Force)
    $stage = Join-Path $parent ('.importando-' + [Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $stage)
    try {
        foreach ($name in $manifest.files) {
            Copy-Item -LiteralPath (Join-Path $run.FullName $name) -Destination $stage
        }
        try {
            [IO.Directory]::Move($stage,$destination)
        } catch {
            if (Test-Path -LiteralPath $destination -PathType Container) { return }
            throw
        }
        Write-Output $destination
    } finally {
        if (Test-Path -LiteralPath $stage -PathType Container) {
            Get-ChildItem -LiteralPath $stage -File | Remove-Item -Force
            Remove-Item -LiteralPath $stage
        }
    }
}

foreach ($broker in Get-ChildItem -LiteralPath $market -Directory) {
    foreach ($child in Get-ChildItem -LiteralPath $broker.FullName -Directory) {
        $relative = Join-Path $broker.Name $child.Name
        if ($broker.Name -cmatch '^(CLEAR|BTG|MT5)-[A-F0-9]{16}$' -and
            $child.Name -cmatch '^[0-9]{8}_[0-9]{6}_[A-F0-9]{16}$') {
            Import-Run $child $relative @('0.01.1','0.01.2')
        } else {
            foreach ($run in Get-ChildItem -LiteralPath $child.FullName -Directory) {
                Import-Run $run (Join-Path $relative $run.Name) '0.01'
            }
        }
    }
}
