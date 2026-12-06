@echo off
setlocal
set "REPO_ROOT=%~dp0.."
pushd "%REPO_ROOT%" >nul
set "PYTHONPATH=%CD%"
set "PYTHONUTF8=1"
py -3 -m tools.agent_loop.loop %*
set "EXIT_CODE=%ERRORLEVEL%"
popd >nul
exit /b %EXIT_CODE%
