[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()

InModuleScope -ModuleName 'Pode' {
    Describe 'IIS Windows authentication token input' {
        BeforeEach {
            Mock Write-PodeErrorLog {}
            $authenticate = Get-PodeAuthWindowsADIISMethod
            # This type deliberately has no CloseHandle. A call would fail the test.
            $options = @{ CloseHandleType = [object] }
        }

        It 'Rejects an empty token without closing a handle' {
            foreach ($value in @($null, '', '  ')) {
                $result = & $authenticate $value $options
                $result.Code | Should -Be 401
            }

            Should -Invoke Write-PodeErrorLog -Exactly -Times 0
        }

        It 'Rejects a null handle and malformed input without a native call' {
            foreach ($value in '0', '0x0', 'wrong', '0x', '10000000000000000') {
                $result = & $authenticate $value $options
                $result.User | Should -BeNullOrEmpty
                $result.Message | Should -Not -BeNullOrEmpty
            }
        }
    }
}
