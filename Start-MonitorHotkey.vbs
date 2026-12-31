Option Explicit
Dim shell, fso, folder, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
folder = fso.GetParentFolderName(WScript.ScriptFullName)
' Give the GPU driver and monitor DDC endpoint time to come up after sign-in.
WScript.Sleep 2000
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\MonitorSwitch.ps1"" daemon -Config """ & folder & "\config.json"" -LogPath """ & folder & "\hotkey.log"""
shell.Run command, 0, False
