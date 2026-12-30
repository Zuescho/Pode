[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'Close-PodeTaskInternal finds the minimal PodeContext in the global scope')]
param(
    [Parameter(Mandatory = $true)]
    [string]
    $Repository,

    # The running command's stop token throws when it is cancelled, as PowerShell 7.6 and 7.7 do
    # themselves when a command of the pipeline ends in that instant.
    [switch]
    $StopFails
)

# Runs in a throwaway process: an exception on the thread that stops a pipeline ends the process.
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Join-Path $Repository 'src') 'Pode.psd1') -Force

$global:PodeContext = @{
    Server = @{ Logging = @{ Logger = @{ IsErrorLoggingEnabled = $false } } }
    Tasks  = @{ Processes = [hashtable]::Synchronized(@{}) }
}

$started = [System.Threading.ManualResetEventSlim]::new($false)
$pipeline = [powershell]::Create()
if ($StopFails) {
    $null = $pipeline.AddScript({
            param($started)
            function Wait-ForStop {
                [CmdletBinding()]
                param()
                $null = $PSCmdlet.PipelineStopToken.Register([Action] { throw 'the stop fails' })
                $started.Set()
                $null = $PSCmdlet.PipelineStopToken.WaitHandle.WaitOne(60000)
            }
            Wait-ForStop
        }).AddArgument($started)
}
else {
    $null = $pipeline.AddScript({
            param($started)
            $started.Set()
            Start-Sleep -Seconds 60
        }).AddArgument($started)
}

# As Invoke-PodeTaskInternal starts a task: the caller owns the result collection.
$result = [System.Management.Automation.PSDataCollection[psobject]]::new()
$handler = $pipeline.BeginInvoke($result, $result)
if (!$started.Wait(20000)) {
    throw 'the task did not start'
}

$process = @{ ID = 'p1'; Task = 'work'; Runspace = @{ Pipeline = $pipeline; Handler = $handler }; Result = $result }
$PodeContext.Tasks.Processes['p1'] = $process

$clock = [System.Diagnostics.Stopwatch]::StartNew()
& (Get-Module Pode) { param($process) Close-PodeTaskInternal -Process $process } $process
$closeMs = $clock.ElapsedMilliseconds

@{
    state   = "$($pipeline.InvocationStateInfo.State)"
    ended   = $handler.AsyncWaitHandle.WaitOne(20000)
    closeMs = $closeMs
    removed = !$PodeContext.Tasks.Processes.ContainsKey('p1')
} | ConvertTo-Json -Compress
