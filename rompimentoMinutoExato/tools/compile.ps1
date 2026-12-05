param(
    [string]$MetaEditor = 'C:\Program Files\Banco BTG Pactual MetaTrader 5\MetaEditor64.exe'
)
$ErrorActionPreference = 'Stop'
$compilerPath = (Resolve-Path -LiteralPath $MetaEditor).Path
$projectPath = Split-Path -Parent $PSScriptRoot
$sources = @('RompimentoMinutoExato_Expert.mq5', 'RompimentoMinutoExato_Indicador.mq5')
foreach ($name in $sources) {
    $source = Join-Path $projectPath $name
    $compileLog = [System.IO.Path]::ChangeExtension($source, '.compile.log')
    $binary = [System.IO.Path]::ChangeExtension($source, '.ex5')
    if (Test-Path -LiteralPath $compileLog) { Remove-Item -LiteralPath $compileLog }
    $started = [DateTime]::UtcNow
    $compileArgs = @('/compile:"' + $source + '"', '/log:"' + $compileLog + '"')
    Start-Process -FilePath $compilerPath -ArgumentList $compileArgs -WindowStyle Hidden -Wait
    if (!(Test-Path -LiteralPath $compileLog)) { throw "MetaEditor nao gerou log: $compileLog" }
    $logText = Get-Content -LiteralPath $compileLog -Raw
    if ($logText -notmatch '0 errors, 0 warnings' -or !(Test-Path -LiteralPath $binary)) {
        throw "Compilacao falhou ou gerou avisos. Consulte $compileLog"
    }
    if ((Get-Item -LiteralPath $binary).LastWriteTimeUtc -lt $started.AddSeconds(-2)) {
        throw "Binario nao foi atualizado: $binary"
    }
    Write-Output "$name : $([regex]::Match($logText, 'Result:[^\r\n]+').Value)"
}
