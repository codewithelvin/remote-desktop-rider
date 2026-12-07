& C:\rider-test\stop-tests.ps1 | Out-Null
Remove-Item C:\rider-test\hover.size -ErrorAction SilentlyContinue
$args0 = (Get-Content C:\rider-test\support.args -Raw).Trim()
& C:\rider-test\run-as-user.ps1 hover.ps1
& C:\rider-test\run-as-user.ps1 support-auto.ps1 $args0
