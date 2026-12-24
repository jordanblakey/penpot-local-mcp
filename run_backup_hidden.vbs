' Runs backup_penpot.ps1 completely hidden (no console window flash)
Dim shell, fso, scriptDir, psCmd
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psCmd = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File """ & scriptDir & "\backup_penpot.ps1"""
shell.Run psCmd, 0, True
