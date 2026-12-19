# Optional Intune custom requirement script (Output: String, Equals, "Yes").
# Paste into the app's requirement rule (not packaged in the .intunewin).
# Only offer the app to editions that honour the lock screen policy.
$ed = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
if ($ed -match '^(Enterprise|Education|IoTEnterprise)') { Write-Output 'Yes' } else { Write-Output 'No' }
