# Azure Landing Zone as Code

<p>
  <img alt="Azure" height="28" src="https://img.shields.io/badge/Microsoft%20Azure-0078D4?style=plastic">
  <img alt="Bicep" height="28" src="https://img.shields.io/badge/Bicep-0078D4?style=plastic">
  <img alt="Azure DevOps" height="28" src="https://img.shields.io/badge/Azure%20DevOps-0078D7?style=plastic">
  <img alt="PowerShell" height="28" src="https://img.shields.io/badge/PowerShell-5391FE?style=plastic">
  <img alt="Pester" height="28" src="https://img.shields.io/badge/Pester-25%20tests%20passing-2E7D32?style=plastic">
</p>

A governed starting point for one application team on Azure. It's written in Bicep, compiled to an ARM template, and deployed by an Azure DevOps pipeline with a what-if preview and an approval gate. Before anything is deployed, 25 Pester tests check the compiled template. After every deployment, a PowerShell script checks the live resources.

## What it builds

- **Resource groups:** network, shared and workload, each tagged with an owner, environment and cost centre.
- **Network:** hub and spoke virtual networks, peered in both directions. Every subnet has a network security group that ends in an explicit deny-all inbound rule, and no rule opens SSH, RDP or all ports to the internet.
- **Key Vault:** RBAC authorization, soft delete, purge protection in production, public network access disabled, and a private endpoint.
- **Storage:** TLS 1.2, HTTPS only, no anonymous blob access, no shared keys (Entra ID only), public network access disabled, blob soft delete, and a private endpoint.
- **Private DNS:** zones for the vault and blob endpoints, linked to both networks, so both names resolve to private IP addresses.
- **Logging:** a Log Analytics workspace that receives logs from the network security groups, Key Vault and Blob storage.
- **Policy:** 4 Azure built-in policies assigned at the subscription. Resources and resource groups must be in a Canadian region, every resource group needs an owner tag, and storage accounts must use secure transfer.
- **Cost:** a monthly budget that emails at 80% of actual spend and at 100% of forecast spend.
- **Access:** the workload team's Entra ID group gets Contributor on its own resource group only.

![Figure 1: resources the template deploys](docs/figure1_architecture.svg)

## Layout

- `bicep/main.bicep`: the subscription-scope entry point (resource groups, modules, budget). `bicep/modules/` holds `network`, `keyvault`, `storage`, `private-endpoint`, `monitoring`, `policy` and `rbac`.
- `bicep/main.parameters.json`: the parameter file for the pipeline and the CLI.
- `arm/main.json`: the compiled ARM template the tests read.
- `pipelines/azure-pipelines.yml`: the Azure DevOps pipeline (validate, what-if, deploy, check).
- `scripts/`: `Invoke-Validation.ps1` (local build, lint and tests), `Test-LandingZone.ps1` (live checks with Az PowerShell) and `Remove-LandingZone.ps1` (teardown with confirmation and `-WhatIf`).
- `tests/LandingZone.Tests.ps1`: 25 Pester tests on the compiled template.
- `docs/RUNBOOK.md`: change process, rollback and incident steps.
- `make_figures.py` and `paperfig.py`: draw the figures and table in `docs/`.

## Pipeline

1. **Validate** (every pull request): compile Bicep to `arm/main.json`, lint it, run the Pester tests and publish the results.
2. **What-if**: preview every create, change and delete at subscription scope.
3. **Deploy** (main branch only): the job targets an Azure DevOps environment, so it waits for an approver before it changes anything.
4. **Check**: `Test-LandingZone.ps1` reads the deployed resources and fails the run if any control is missing, which also catches settings someone changed in the portal.

![Figure 2: change process](docs/figure2_pipeline.svg)

![Table 1: controls and where each is checked](docs/table1_controls.svg)

## Run the checks locally

Needs the Bicep CLI (`winget install Microsoft.Bicep`) and Pester 5 or later (`Install-Module Pester -Scope CurrentUser`).

```powershell
./scripts/Invoke-Validation.ps1
```

All 25 tests pass. Changing a single setting in the compiled template, such as turning anonymous blob access back on, makes the matching test fail.

## Deploy

1. Use a subscription where you can assign policies and roles (Owner, or Contributor plus User Access Administrator).
2. In Azure DevOps, import this repository, create an Azure Resource Manager service connection named `sc-landing-zone` (workload identity federation), create an environment named `landing-zone-dev` with an Approvals check, and create a pipeline from `pipelines/azure-pipelines.yml`.
3. Set `budgetContactEmail` in `bicep/main.parameters.json`.
4. Run the pipeline. From a terminal instead:

```powershell
az deployment sub what-if --location canadacentral --template-file bicep/main.bicep --parameters bicep/main.parameters.json
az deployment sub create  --location canadacentral --template-file bicep/main.bicep --parameters bicep/main.parameters.json
./scripts/Test-LandingZone.ps1 -Prefix lz -EnvironmentName dev
```

Private endpoints and Log Analytics bill while they run, so remove a demo deployment when you're done:

```powershell
./scripts/Remove-LandingZone.ps1 -Prefix lz -EnvironmentName dev -WhatIf
./scripts/Remove-LandingZone.ps1 -Prefix lz -EnvironmentName dev
```

## Design choices

- **Private endpoints instead of IP allow-lists.** Key Vault and storage have public network access disabled, so the only way in is from the peered networks through private DNS.
- **RBAC on Key Vault instead of access policies.** Access is granted and audited the same way as every other Azure role.
- **No shared keys on storage.** Every request has to authenticate with Entra ID, so access shows up in the logs under a named identity.
- **Purge protection in production only.** It can't be turned off once enabled, and dev environments are rebuilt often.
- **Policies at the subscription.** They also cover resources created outside this template, such as in the portal.
- **What-if before every deployment, and approval on main only.** Reviewers see the exact changes before they approve.

## Limitations

- It covers one subscription. A full enterprise landing zone uses management groups and separate platform subscriptions for connectivity, identity and management.
- The hub has no Azure Firewall or VPN gateway yet, so it doesn't route traffic. Adding a firewall and route tables is the next step.
- It doesn't turn on Microsoft Defender for Cloud plans or use a custom policy initiative.
- The template compiles, lints cleanly and passes its 25 tests locally. The live checks in `Test-LandingZone.ps1` run after the first deployment.
