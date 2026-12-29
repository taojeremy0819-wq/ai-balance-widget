Option Explicit
Dim fso, sh, folder, exe, script, result
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
folder = fso.GetParentFolderName(WScript.ScriptFullName)
exe = sh.ExpandEnvironmentStrings("%WINDIR%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
script = folder & "\Start-WorkBuddyEdition.ps1"
sh.CurrentDirectory = folder
result = sh.Run("""" & exe & """ -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File """ & script & """", 0, True)
If result <> 0 Then
    MsgBox "AI ??????????" & vbCrLf & _
        "??? startup-error.log ?????" & vbCrLf & _
        folder, vbOKOnly + vbExclamation, "AI ?????"
End If