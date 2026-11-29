# Runbook

## Making a change

1. Change the Bicep on a branch and open a pull request. The Validate stage compiles, lints and runs the Pester tests.
2. If a change weakens a control on purpose, update the matching test in the same pull request and explain why in the description.
3. After merge, read the what-if output. Look for deletes and for changes to network security groups, policy assignments and role assignments.
4. Approve the Deploy stage only when the what-if matches the pull request.
5. The Check stage runs `Test-LandingZone.ps1`. A failed check fails the run.

## Rolling back

- **Template change:** revert the commit and let the pipeline redeploy. Deployments are incremental, so a revert restores settings but doesn't delete resources the change added. Remove those by hand after checking what-if.
- **Policy assignment that blocks work:** set its `enforcementMode` to `DoNotEnforce` in `modules/policy.bicep` and redeploy. The policy keeps reporting compliance but stops denying.
- **Network security group rule:** revert the rule and redeploy. In an outage, change the rule in the portal first, then commit the same change so the next deployment doesn't undo the fix.

## When something breaks in production

1. **Confirm the scope.** Which applications are affected and since when? Check Azure Service Health first to rule out a platform incident.
2. **Check recent changes.** Most outages follow a change. List the latest deployments with `az deployment sub list --query "[0:5].{name:name, time:properties.timestamp, state:properties.provisioningState}"` and check the Activity log for portal changes.
3. **Check the logs.** Starting-point queries for Log Analytics:

```kusto
// Key Vault requests that failed, by operation
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.KEYVAULT" and TimeGenerated > ago(1h)
| where httpStatusCode_d >= 400
| summarize failures = count() by OperationName, httpStatusCode_d

// Network security group rules that matched, by rule and direction
AzureDiagnostics
| where Category == "NetworkSecurityGroupEvent" and TimeGenerated > ago(1h)
| summarize hits = count() by ruleName_s, direction_s, type_s
```

4. **Decide: roll back or fix forward.** Roll back when a recent change lines up with the start of the incident. Fix forward only when the cause is understood and the fix is small.
5. **Keep people informed.** Post what's affected, what's being tried and when the next update comes, even if nothing has changed.
6. **Afterwards:** write down the cause and add a Pester test or a check in `Test-LandingZone.ps1` so the same problem fails the pipeline next time.
