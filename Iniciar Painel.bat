@echo off
setlocal
title Painel de Suporte Windows
pushd "%~dp0" || exit /b 1
if not exist "Painel.ps1" (
    echo Extraia todos os arquivos do ZIP antes de iniciar o painel.
    pause
    popd
    exit /b 1
)
echo Iniciando o painel. Mantenha esta janela aberta durante o uso.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "$exe = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'; if (!(Test-Path -LiteralPath $exe)) { $exe = (Get-Command pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }; if (!$exe) { $exe = Get-AppxPackage -Name 'OpenAI.CodexPrimaryRuntime.*' -ErrorAction SilentlyContinue | Sort-Object Version -Descending | ForEach-Object { Join-Path $_.InstallLocation 'dependencies\native\powershell\pwsh.exe' } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1 }; if (!$exe) { Write-Host 'PowerShell 7 nao encontrado. Instale o PowerShell 7 e tente novamente.'; exit 1 }; & $exe -NoLogo -NoProfile -File '.\Painel.ps1'; exit $LASTEXITCODE"
if errorlevel 1 (
    echo Falha ao iniciar. Confira a mensagem acima.
    pause
    popd
    exit /b 1
)
popd
endlocal
