@echo off
call "%~dp0loop.cmd" check --full %*
exit /b %ERRORLEVEL%
