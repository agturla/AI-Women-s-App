@echo off
:: ============================================================
:: CycleNourish PH — Push to GitHub
:: Run this once from your project folder.
:: Double-click or run in Command Prompt / PowerShell.
:: ============================================================

echo.
echo  CycleNourish PH — GitHub Setup
echo  ================================
echo.

:: Navigate to project folder (adjust if your path differs)
cd /d "C:\Users\AlexieG\Claude\Projects\Project AI Women's Health"

:: Remove any leftover lock files from a previous failed init
if exist .git\config.lock del /f .git\config.lock

:: Initialize git (safe to run even if already inited)
git init
git branch -M main

:: Configure your identity
git config user.email "alexgrace.turla@gmail.com"
git config user.name "Alex Turla"

:: Set the remote (removes old one first if it exists)
git remote remove origin 2>nul
git remote add origin https://github.com/agturla/AI-Women-s-App.git

:: Stage all project files (skip temp Office lock files)
git add "CycleNourish_Beta_Collector.html"
git add "CycleNourish_PH_Data_Model.html"
git add "CycleNourish_PH_Prototype_v2.html"
git add "CycleNourish_PH_Prototype.html"
git add "CycleNourish_PH_Validation_Playbook.md"
git add "CycleNourish_PH_Feature_Roadmap.docx"
git add "CycleNourish_PH_Food_Database.xlsx"
git add "CycleNourish_Supabase_Setup.sql"
git add "push_to_github.bat"

:: Commit
git commit -m "Initial commit — CycleNourish PH beta app, data model, prototype, validation playbook, food database"

:: Pull first if repo already has a README (avoids rejected push)
git pull origin main --allow-unrelated-histories --no-edit 2>nul

:: Push
echo.
echo  Pushing to GitHub...
echo  (A browser window may open for you to log in to GitHub)
echo.
git push -u origin main

echo.
echo  Done! Check your repo at:
echo  https://github.com/agturla/AI-Women-s-App
echo.
pause
