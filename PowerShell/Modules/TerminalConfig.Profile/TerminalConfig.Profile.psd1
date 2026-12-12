@{
    RootModule        = 'TerminalConfig.Profile.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = 'a7d4e1b9-2c83-4f56-9d0a-6b8e3f1c2d45'
    Author            = 'ErgeAIA'
    Description       = 'TerminalConfig 配置分组加载器：把 groups.json + help.json 的计划变成实际生效的配置'
    PowerShellVersion = '7.0'
    FunctionsToExport = @(
        'Invoke-ProfilePlan', 'Invoke-ProfileGroup', 'Get-ProfileStatus', 'Get-ErgeColors',
        'Write-ErgeLogo', 'Show-ErgeWelcome', 'Get-ErgeHardwareLabel', 'Register-ZoxideCompleter',
        'Register-ZoxidePredictor', 'Register-ErgeFunctionStub', 'Invoke-ErgeFunction', 'Invoke-InGlobalScope',
        'Get-ProfilePendingCode', 'Get-ZoxideCompleterCode', 'Get-ZoxidePredictorCode', 'Invoke-ProfileItem',
        'Resolve-ErgeRealPath', 'Find-ErgeRepoRoot', 'Clear-ErgeHost',
        'Show-ErgeHelp', 'Show-ErgeProfile', 'Get-ErgeManifest', 'Get-ErgeEnvStateMap', 'Get-GpuMemoryInfo', 'Select-ErgeHelpEntries',
        'Invoke-ErgeLl', 'Invoke-ErgeLa', 'Invoke-ErgeLt', 'Resolve-ErgeMonitorBackend'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    RequiredModules   = @()
}
