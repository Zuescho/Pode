[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()

# [Orbital-Command patch 12] Close-PodeTaskInternal on a running task. The fixture runs in a
# throwaway process of this edition: an exception on the thread that stops a pipeline ends the
# process, so the test process could not report it.
Describe 'Close-PodeTaskInternal on a running task' {
    BeforeAll {
        $repository = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $fixture = Join-Path $PSScriptRoot 'fixtures/TaskStop.ps1'

        function Invoke-TaskStopFixture {
            param([switch]$StopFails)

            $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$fixture`" -Repository `"$repository`""
            if ($StopFails) {
                $arguments += ' -StopFails'
            }

            $start = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path, $arguments)
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.RedirectStandardOutput = $true
            $start.RedirectStandardError = $true

            $process = [System.Diagnostics.Process]::Start($start)
            try {
                $stdout = $process.StandardOutput.ReadToEndAsync()
                $stderr = $process.StandardError.ReadToEndAsync()
                if (!$process.WaitForExit(180000)) {
                    $process.Kill()
                    throw 'Task stop fixture exceeded 180 seconds'
                }
                if ($process.ExitCode -ne 0) {
                    throw "Task stop fixture ended with exit code $($process.ExitCode): $($stderr.Result)"
                }
                return ($stdout.Result | ConvertFrom-Json)
            }
            finally {
                $process.Dispose()
            }
        }
    }

    It 'stops the task within the wait and removes it' {
        $closed = Invoke-TaskStopFixture
        $closed.state | Should -Be 'Stopped'
        $closed.ended | Should -BeTrue
        $closed.closeMs | Should -BeLessThan 3000
        $closed.removed | Should -BeTrue
    }

    # PipelineStopToken came with PowerShell 7.6, the first version whose stop can throw.
    It 'survives a stop that throws inside PowerShell' -Skip:($null -eq [System.Management.Automation.PSCmdlet].GetProperty('PipelineStopToken')) {
        $closed = Invoke-TaskStopFixture -StopFails
        $closed.state | Should -Be 'Stopped'
        $closed.ended | Should -BeTrue
        $closed.removed | Should -BeTrue
    }
}
