BeforeAll {
    . (Join-Path $PSScriptRoot '../src/Greeting.ps1')
}

Describe 'Get-Greeting' {
    It 'greets by name' {
        Get-Greeting -Name 'Ada' | Should -Be 'Hello, Ada'
    }

    It 'ignores whitespace around the name' {
        Get-Greeting -Name '  Ada ' | Should -Be 'Hello, Ada'
    }
}
