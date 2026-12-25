param(
    [string]$ProjectPath = (Get-Location).Path,
    [string]$ReportPath = "",
    [switch]$ExtendedRules
)
$ErrorActionPreference = "Stop"
$project = (Resolve-Path -LiteralPath $ProjectPath).Path
if (-not (Test-Path -LiteralPath $project -PathType Container)) { throw "ProjectPath must be a directory." }
if (-not $ReportPath) {
    $ReportPath = Join-Path $project (".security-reports/" + (Get-Date -Format "yyyyMMdd-HHmmss-fff"))
}
New-Item -ItemType Directory -Path $ReportPath -Force | Out-Null
$report = (Resolve-Path -LiteralPath $ReportPath).Path
$rules = Join-Path (Split-Path $PSScriptRoot -Parent) "semgrep-local.yml"
$results = [System.Collections.Generic.List[object]]::new()

function Invoke-LocalSecurityTool {
    param([string]$Name, [string[]]$ToolArgs, [string]$OutputFile, [int[]]$AcceptedCodes = @(0,1))
    $command = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) {
        $results.Add([pscustomobject]@{ tool=$Name; status="skipped: not installed" })
        return
    }
    try {
        if ($OutputFile) {
            & $command.Source @ToolArgs 2>$null | Set-Content -LiteralPath $OutputFile -Encoding utf8
        } else {
            & $command.Source @ToolArgs *> $null
        }
        $code = $LASTEXITCODE
        $status = if ($AcceptedCodes -contains $code) { "finished; review results" } else { "error or incomplete" }
        $results.Add([pscustomobject]@{ tool=$Name; status=$status; exitCode=$code })
    } catch {
        $results.Add([pscustomobject]@{ tool=$Name; status="execution failed" })
    }
}

$semConfig = if ($ExtendedRules) { "p/security-audit" } else { $rules }
Invoke-LocalSecurityTool -Name semgrep -ToolArgs @("scan","--config",$semConfig,"--json","--output",(Join-Path $report "semgrep.json"),$project) -AcceptedCodes @(0)
Invoke-LocalSecurityTool -Name gitleaks -ToolArgs @("dir",$project,"--redact=100","--report-format","json","--report-path",(Join-Path $report "gitleaks.json"))
$leakReport = Join-Path $report "gitleaks.json"
if (Test-Path -LiteralPath $leakReport) {
    try {
        $leaks = @(Get-Content -LiteralPath $leakReport -Raw | ConvertFrom-Json)
        foreach ($leak in $leaks) {
            foreach ($field in @("Secret","Match","Line")) {
                if ($leak.PSObject.Properties[$field]) { $leak.$field = "[redacted]" }
            }
        }
        ConvertTo-Json -InputObject $leaks -Depth 20 | Set-Content -LiteralPath $leakReport -Encoding utf8
    } catch {
        $results.Add([pscustomobject]@{ tool="gitleaks-report"; status="redaction failed; do not share report" })
    }
}
Invoke-LocalSecurityTool -Name trivy -ToolArgs @("fs","--scanners","vuln,misconfig","--skip-dirs",$report,"--format","json","--output",(Join-Path $report "trivy.json"),$project) -AcceptedCodes @(0)
Invoke-LocalSecurityTool -Name osv-scanner -ToolArgs @("scan","source","-r",$project,"--format","json") -OutputFile (Join-Path $report "osv.json") -AcceptedCodes @(0,1)
$results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $report "summary.json") -Encoding utf8
$results | Format-Table -AutoSize
Write-Output "Reports: $report"
Write-Output "Reports may contain sensitive code or metadata. Review before sharing."
