@echo off
cd /d "%~dp0"
python tool\seed_demo.py
if errorlevel 1 pause
