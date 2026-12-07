@echo off
rem Start het Krachtwereld kantinescherm-project met Claude Code.
set "D=%USERPROFILE%\Documents\krachtwereldtracker"
where git >nul 2>nul || (echo Git ontbreekt. Installeer eerst: winget install Git.Git & exit /b 1)
where claude >nul 2>nul || (echo Claude Code ontbreekt. Installeer eerst Claude Code. & exit /b 1)
if not exist "%D%\.git" git clone https://github.com/krachtwereldtracker-nl/krachtwereldtracker-nl.github.io.git "%D%"
cd /d "%D%"
git pull -q
claude "Lees CLAUDE.md. We gaan verder met het Krachtwereld kantinescherm."
