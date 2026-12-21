# Container Security CI + Argo CD GitOps

This kit automates the container security lifecycle for the `container-security-lab` project. Trivy runs inside GitHub-hosted Actions runners through `aquasecurity/trivy-action`; you do **not** install Trivy on your Windows laptop.

## Pipeline flow

1. Push or pull request to `main` starts GitHub Actions. A scheduled daily run also refreshes vulnerability intelligence and rescans the current source/base image.
2. GitHub-hosted runner builds the Docker image.
3. Trivy generates image vulnerability JSON, CycloneDX SBOM, Kubernetes/IaC config report, and repository secret report.
4. Reports are uploaded as a GitHub Actions artifact even if a security gate fails.
5. Image gate blocks fixed HIGH/CRITICAL findings; config gate blocks HIGH/CRITICAL misconfigurations; secret gate blocks detected secrets.
6. Only after all gates pass on a push to `main` (or a manually dispatched run on `main`), the workflow assumes an AWS IAM role using GitHub OIDC, pushes the exact scanned image to ECR, and resolves its immutable digest.
7. The workflow updates `k8s/deployment.yaml` to the ECR digest and commits the change.
8. Argo CD detects the Git change and automatically syncs it to EKS. Argo CD, not GitHub Actions, talks to the Kubernetes API.

## Copy into the existing project

Copy/merge these paths into the existing `container-security-lab` repository:

- `.github/workflows/container-security-gitops.yml`
- `Dockerfile` (replaces the current Dockerfile)
- `.dockerignore`
- `k8s/namespace.yaml`
- `k8s/deployment.yaml`
- `k8s/service.yaml`
- `k8s/networkpolicy.yaml`
- `argocd/application.yaml` (one-time Argo CD bootstrap)

Keep your existing `app.py`. Do not overwrite it with a different application.

## GitHub configuration (one-time)

1. Set the repository's default branch to `main`, or change the workflow branch filters and push condition to the branch you use.
2. In GitHub repository Settings -> Secrets and variables -> Actions, add secret `AWS_ROLE_ARN` with the ARN of the IAM role that trusts this repository via GitHub OIDC.
3. Add repository variable `ENABLE_ECR_PUBLISH` and set it to `true` only after AWS OIDC and the ECR repository are configured. If this variable is missing or not `true`, the workflow performs CI scanning only and skips publishing/deployment.
4. The workflow defaults to AWS region `ap-south-1` and ECR repository `container-sec-lab`; change the workflow `env` values if needed. Daily scheduled and pull-request runs scan but do not publish. Publishing also requires the `ENABLE_ECR_PUBLISH=true` repository variable.
5. Ensure GitHub Actions is allowed to write repository contents. The publish job has `contents: write` because it commits the new image digest to the GitOps manifest.
6. If branch protection prevents the bot commit, use a separate GitOps repository or configure an approved GitHub App/bot workflow for manifest updates. Do not weaken production branch protections just for the lab.

## AWS one-time configuration

1. Create/reuse the IAM OIDC identity provider `https://token.actions.githubusercontent.com` with audience `sts.amazonaws.com`.
2. Create an IAM role using `aws/github-oidc-trust-policy.template.json`. Replace `ACCOUNT_ID`, `OWNER`, and `REPOSITORY` exactly. Restrict the trust to `refs/heads/main`.
3. Attach `aws/ecr-push-policy.template.json` to that role after replacing `ACCOUNT_ID`. It grants ECR push and image-describe permissions only for this repository, plus the required authorization-token permission.
4. Create the ECR repository `container-sec-lab` once in `ap-south-1`, preferably with tag immutability and scan-on-push enabled. The workflow deliberately does not create AWS infrastructure or grant itself broad permissions.
5. Store the role ARN as GitHub Actions secret `AWS_ROLE_ARN`. Do not store long-lived AWS access keys in GitHub.

The role does not need EKS permissions. Argo CD deploys from Git, so the CI runner does not need direct Kubernetes credentials.

## Argo CD one-time bootstrap

1. Replace `OWNER/REPOSITORY` in `argocd/application.yaml` with the actual GitHub owner and repository.
2. Ensure Argo CD can read the repository. For a private repository, configure the repo credential in Argo CD using your existing secure repo connection.
3. Apply the Application once to the cluster where Argo CD is installed:

   `kubectl apply -f argocd/application.yaml`

After this bootstrap, each successful push to `main` updates the manifest. Argo CD automatically syncs the new digest. You do not run `kubectl apply` for each release.

## Security policy behavior

- The JSON image scan reports all detected vulnerabilities and does not fail the job by itself.
- The image policy gate blocks HIGH and CRITICAL vulnerabilities that have a fix available (`ignore-unfixed: true`). Unfixed findings remain in the uploaded report and still require risk tracking; they are not treated as harmless.
- The config policy gate blocks HIGH and CRITICAL configuration findings.
- The repository secret gate blocks detected secrets.
- If a gate fails, the ECR publish job is skipped.
- The SBOM command creates an inventory. Trivy's CycloneDX mode does not include vulnerability findings by default; the separate JSON vulnerability report is the source for vulnerability results.

## Important note about the current scan

The supplied scan output showed several HIGH findings in Debian base-image packages (including SQLite, systemd and ncurses-related packages) and Python `pip` metadata findings. The replacement Dockerfile runs `apt-get update && apt-get upgrade` during build and upgrades pip. This is a remediation attempt, not a guarantee that every finding will disappear. The pipeline must be run and the reports reviewed. Do not suppress CVEs just to make the build green.

## Local workflow

Local Docker testing is optional. You do not need local Trivy. Commit and push the files; GitHub Actions installs/runs Trivy in its runner automatically. Download the `container-security-reports-<run_id>` artifact from the workflow run to review the JSON reports and SBOM.

## Lab limits / production hardening

- This same-repository GitOps commit pattern is suitable for a lab. For production, prefer a separate protected GitOps repository and GitHub App or another approved identity for manifest updates.
- Pin third-party Actions to verified full commit SHAs in production and update them through a controlled process.
- Add image signature verification (for example, Cosign) and an admission policy in EKS before production rollout.
- Confirm that the EKS cluster's CNI enforces Kubernetes NetworkPolicy. Otherwise the NetworkPolicy object may not enforce traffic restrictions.
- Review the remediation threshold with the security team. Risk decisions should include KEV/exploitability, exposure, asset criticality and exceptions, not CVSS alone.
