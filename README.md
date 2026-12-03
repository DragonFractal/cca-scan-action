<p align="center">
  <a href="https://cca.dragonfractal.com">
    <img src="https://raw.githubusercontent.com/DragonFractal/cca-scan-action/main/assets/cca-df-logo.png" alt="Cloud Cost Analyzer — by DragonFractal" width="820">
  </a>
</p>

<h1 align="center">💰 CCA Cost Scan — GitHub Action</h1>

<p align="center">
  <a href="https://github.com/marketplace/actions/cca-cost-scan"><img src="https://img.shields.io/badge/Marketplace-CCA%20Cost%20Scan-2088FF?logo=github" alt="GitHub Marketplace"></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-Apache_2.0-blue.svg" alt="License: Apache 2.0"></a>
  <a href="https://cca.dragonfractal.com"><img src="https://img.shields.io/badge/Powered%20by-Cloud%20Cost%20Analyzer-blue" alt="Powered by Cloud Cost Analyzer"></a>
</p>

Scan your cloud infrastructure for cost-optimization opportunities straight from CI, and get the savings posted right on your pull request — powered by [**Cloud Cost Analyzer (CCA)**](https://cca.dragonfractal.com).

```yaml
- uses: dragonfractal/cca-scan-action@v1
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
```

That one step pulls the CCA container, scans your AWS account, and comments a findings summary on the PR. No install, no config files.

---

## Contents

- [Why](#why)
- [Get started in 3 steps](#get-started-in-3-steps)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [The PR comment](#the-pr-comment)
- [When a scan fails](#when-a-scan-fails)
- [How it works](#how-it-works)
- [Documentation & support](#documentation--support)
- [License](#license)

---

**Coverage: AWS fully supported · Azure in BETA · GCP roadmap.** See
[Scan Azure instead of AWS](#scan-azure-instead-of-aws) for what BETA means in practice.

**Detection and recommendations only.** This action never modifies, resizes, or deletes
anything in your cloud account — read-only in, a report out. If you want something fixed,
you make the change.

## Why

- **Catch waste before it ships.** Idle instances, unattached volumes, oversized databases — surfaced on the PR that introduces them.
- **Zero footprint.** Runs as a container; nothing to install into your repo or runners beyond Docker.
- **Actionable.** Every finding comes with an estimated monthly saving, ranked highest-first.
- **CI-native.** Standard inputs/outputs, a sticky PR comment, and an optional failure threshold to gate merges.
- **Read-only, always.** The scan only ever reads/describes your resources and cost data. It cannot and will not change anything in your account.

## Get started in 3 steps

1. **Create a CCA account** and generate an API key from your dashboard at **[cca.dragonfractal.com](https://cca.dragonfractal.com?utm_source=github_action&utm_medium=readme&utm_campaign=quickstart)**. (See [Getting Started](https://cca.dragonfractal.com/docs) for the walkthrough.)
2. **Add the key as a repository secret** named `CCA_API_KEY`
   → *Settings → Secrets and variables → Actions → New repository secret*.
3. **Add the workflow** below. That's it.

```yaml
name: Cost Scan
on: [pull_request]

permissions:
  id-token: write        # to assume your AWS role via OIDC
  contents: read
  pull-requests: write   # to post the results comment

jobs:
  scan:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      # Provide AWS credentials however you already do — OIDC role recommended.
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: ${{ secrets.AWS_ROLE_ARN }}
          aws-region: us-east-1

      - uses: dragonfractal/cca-scan-action@v1
        with:
          api-key: ${{ secrets.CCA_API_KEY }}
```

## Prerequisites

| Need | How |
|------|-----|
| **A CCA API key** | Sign up at [cca.dragonfractal.com](https://cca.dragonfractal.com) and create one in your dashboard. Store it as the `CCA_API_KEY` secret. |
| **AWS credentials** | Configure them in the job before this step — an OIDC role via [`aws-actions/configure-aws-credentials`](https://github.com/aws-actions/configure-aws-credentials) is recommended. The action reads the standard `AWS_*` environment variables. |
| **Read-only access** | The scan only needs read/describe + Cost Explorer permissions. Grant a **read-only** role — never deploy credentials. See the [permissions guide](https://cca.dragonfractal.com/docs). |
| **`pull-requests: write`** | Required for the PR comment. Omit only if you set `comment-on-pr: 'false'`. |
| **Docker on the runner** | Provided on GitHub-hosted `ubuntu-latest`. Self-hosted runners must have Docker available. |

## Usage examples

### Comment cost findings on every PR

```yaml
- uses: dragonfractal/cca-scan-action@v1
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
```

### Fail the build when there are too many findings

```yaml
- uses: dragonfractal/cca-scan-action@v1
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
    fail-on-findings: '20'   # fail if more than 20 findings
```

### Scheduled weekly scan (no PR comment)

```yaml
name: Weekly Cost Scan
on:
  schedule:
    - cron: '0 9 * * 1'   # Mondays at 09:00 UTC

jobs:
  scan:
    runs-on: ubuntu-latest
    steps:
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: ${{ secrets.AWS_ROLE_ARN }}
          aws-region: us-east-1

      - uses: dragonfractal/cca-scan-action@v1
        with:
          api-key: ${{ secrets.CCA_API_KEY }}
          comment-on-pr: 'false'
```

### Scan a specific region and use outputs

```yaml
- uses: dragonfractal/cca-scan-action@v1
  id: cca
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
    regions: us-west-2

- name: Show results
  run: |
    echo "Findings: ${{ steps.cca.outputs.findings-count }}"
    echo "Savings:  \$${{ steps.cca.outputs.total-savings }}/mo"
    echo "Status:   ${{ steps.cca.outputs.scan-status }}"
```

### Scan several AWS regions

With **CLI 0.4.2 or newer** one run scans every region you list, each with its own clients:

```yaml
- uses: dragonfractal/cca-scan-action@v1
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
    regions: us-east-1,us-west-2,eu-west-1
```

The action runs the CLI in the image it pulls, and `version` defaults to `latest`, so a default
run uses 0.4.2 or newer once that release is published. Before it, and with an older pinned
`version`, AWS scans cover **one region per run**: the action reads the CLI version from the image
and, when more than one distinct region is given to an older one, fails before anything is
scanned with an error that names the version and says to run once per region. If the version
cannot be read, it fails the same way. A matrix does that, and gives each region its own results
file:

```yaml
jobs:
  cca:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        region: [us-east-1, us-west-2, eu-west-1]
    steps:
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: ${{ secrets.AWS_ROLE_ARN }}
          aws-region: ${{ matrix.region }}
      - uses: dragonfractal/cca-scan-action@v1
        with:
          api-key: ${{ secrets.CCA_API_KEY }}
          regions: ${{ matrix.region }}
          output-file: cca-${{ matrix.region }}.json
          comment-on-pr: 'false'
```

Azure takes several comma-separated locations in one run, with any CLI version.

### Scan Azure instead of AWS

> **Azure is in BETA.** Authentication and resource collection work as described below,
> but Azure coverage is narrower than AWS: fewer detection rules are verified against
> real Azure resources, so treat Azure findings as a starting point, not a complete
> picture. AWS remains the fully-supported provider. GCP is not supported (roadmap only).

Set `provider: azure` and give the job Azure credentials however you already do —
the action forwards the standard `AZURE_*` environment variables into the scan.

**Service principal secret** (simplest for the container):

```yaml
- uses: dragonfractal/cca-scan-action@v1
  env:
    AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
    AZURE_CLIENT_SECRET: ${{ secrets.AZURE_CLIENT_SECRET }}
    AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
    AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
  with:
    api-key: ${{ secrets.CCA_API_KEY }}
    provider: azure
```

**OIDC (no stored secret)** — `azure/login` writes a federated token file, which
the action mounts into the container automatically:

```yaml
permissions:
  id-token: write
  contents: read
steps:
  - uses: azure/login@v2
    with:
      client-id: ${{ secrets.AZURE_CLIENT_ID }}
      tenant-id: ${{ secrets.AZURE_TENANT_ID }}
      subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

  - uses: dragonfractal/cca-scan-action@v1
    with:
      api-key: ${{ secrets.CCA_API_KEY }}
      provider: azure
```

The scan needs only the **Reader** role (plus **Cost Management Reader** for cost data)
on the subscription.

> **Tip:** pin to the moving major tag `@v1` to get non-breaking updates automatically, or pin an exact release like `@v1.3.0` for full reproducibility.

## Inputs

| Input | Required | Default | Description |
|-------|----------|---------|-------------|
| `api-key` | **Yes** | — | Your CCA API key ([get one](https://cca.dragonfractal.com)). |
| `provider` | No | `aws` | Cloud provider to scan (`aws`, `azure`). |
| `regions` | No | `us-east-1` | The region(s) to scan, comma-separated, e.g. `us-west-2` or `us-east-1,us-west-2`. **Several AWS regions need CLI 0.4.2 or newer**; with an older CLI more than one fails before anything is scanned, so use a matrix to cover several (see above). Azure takes comma-separated locations. If you leave it empty the scan covers `us-east-1` only, not all regions. |
| `service-url` | No | `https://cca.dragonfractal.com` | CCA service endpoint. |
| `version` | No | `latest` | CCA container image tag. |
| `output-file` | No | `cca-scan-results.json` | Path for the JSON results file. |
| `comment-on-pr` | No | `true` | Post the summary as a PR comment (on `pull_request` events). |
| `fail-on-findings` | No | `0` | Fail the action if findings exceed this threshold (`0` = never). |
| `fail-on-scan-error` | No | `true` | Fail the action if the scan can't run at all (vs. finding nothing). |

## Outputs

| Output | Description |
|--------|-------------|
| `findings-count` | Number of findings detected. |
| `total-savings` | Total potential monthly savings, in USD. |
| `scan-status` | `ok` if the scan completed, `failed` if it could not run. |
| `scan-error` | When the scan failed: the CLI's own `Error:` and `Fix:` lines (at most four), with exact credential values masked. Empty when the scan ran. |

## The PR comment

On `pull_request` events (and with `comment-on-pr` enabled, the default) the action posts a comment containing:

- a summary table — total findings and estimated monthly savings,
- the **top 10 findings** by savings, and
- a link back to Cloud Cost Analyzer.

The comment is **sticky**: subsequent runs on the same PR update the existing comment in place rather than stacking a new one on every push.

## When a scan fails

A scan that **can't run** — bad credentials, an unreachable service, a wrong image tag — is reported as a **failure**, never as a misleading "0 findings". When this happens the action:

- prints a clear `::error::` annotation with the likely cause, followed by the first `Error:` line the CLI reported,
- writes a **CCA scan failed** section to the job's step summary with the CLI's `Error:` and `Fix:` lines and what to do next,
- exposes those lines as the `scan-error` output (exact values of your API key and cloud credentials are masked; the runner is also asked to mask them in the log),
- posts a **⚠️ Scan Failed** PR comment instead of a `$0 / 0 findings` result,
- sets `scan-status: failed`, and
- **fails the action** so it can't pass silently.

Example (sample text, not from a real run) in the step summary:

```
Error: AZURE_SUBSCRIPTION_ID is set to ***, but these Azure credentials cannot see that subscription.
Fix: correct or unset AZURE_SUBSCRIPTION_ID, or choose one with --account <subscription-id>.
```

Prefer a visible warning over a hard failure? Set `fail-on-scan-error: 'false'` — the error annotation and comment still appear, but the run stays green. A scan that runs and genuinely finds nothing is always `ok`.

## How it works

The action is a lightweight composite wrapper. On each run it:

1. Pulls the CCA container image (`dragonfractal/cca:<version>`) and, for an AWS scan of several regions, checks that its CLI is 0.4.2 or newer.
2. Runs a scan against your cloud account, using the AWS credentials already present in the job environment. Your API key is passed via the `CCA_API_KEY` environment variable — never on the command line.
3. Parses the JSON results to produce the action outputs, the PR comment, and the optional failure threshold.

No credentials or results leave your runner except the scan request to the CCA service you configure via `service-url`.

**What it never does:** the scan only ever reads and describes resources (and reads cost
data). It has no code path that creates, modifies, resizes, or deletes anything in your
account — it reports, it does not act. Acting on a finding is always a decision you make
and a change you apply yourself.

## Documentation & support

- 📖 **Documentation:** [cca.dragonfractal.com/docs](https://cca.dragonfractal.com/docs)
- 🖥️ **CLI installation:** [cca.dragonfractal.com/docs/cli/installation](https://cca.dragonfractal.com/docs/cli/installation)
- 🌐 **Cloud Cost Analyzer:** [cca.dragonfractal.com](https://cca.dragonfractal.com)
- 🐛 **Issues & requests:** [open an issue](https://github.com/DragonFractal/cca-scan-action/issues)

## Changelog

See [CHANGELOG.md](./CHANGELOG.md) for release history. `v1` always tracks the latest
`v1.x.y`; pin an exact tag (e.g. `@v1.4.0`) for full reproducibility.

## License

[Apache 2.0](./LICENSE) © DragonFractal — see [`NOTICE`](./NOTICE) for attribution.
