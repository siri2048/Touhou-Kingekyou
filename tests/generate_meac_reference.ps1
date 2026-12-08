$testDirectory = $PSScriptRoot
Add-Type -Path (Join-Path $testDirectory 'meac_terra_blade_reference.cs')
$trace = [MeacTerraBladeReference]::Trace()
ConvertTo-Json -InputObject $trace -Depth 5 | Set-Content -LiteralPath (Join-Path $testDirectory 'meac_terra_blade_reference.json') -Encoding utf8
Write-Output 'Generated 42 source AI samples using independent C# float32 matrices.'
