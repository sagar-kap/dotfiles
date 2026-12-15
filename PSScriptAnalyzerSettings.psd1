@{
    Severity     = @('Error', 'Warning')

    ExcludeRules = @(
        # update-all.ps1 is an interactive console script: coloured
        # Write-Host output is the whole point, and nothing consumes its
        # pipeline output.
        'PSAvoidUsingWriteHost'
    )
}
