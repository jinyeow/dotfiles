# Azure DevOps CLI: TF400813 with a personal Microsoft account

The `azure-devops` extension for the Azure CLI fails for a personal Microsoft account (MSA) that signs
in with `az login` to an organization backed by Microsoft Entra ID. Every `az devops` and `az boards`
command returns:

```
ERROR: TF400813: The user '<id>' is not authorized to access this resource.
```

The account is a member of the organization, and the web portal works. This page tells you how to
confirm the cause, and how to patch a local copy of the extension so that `az boards` works. It was
found and tested with azure-cli 2.94.0 and azure-devops 1.0.12 in December 2026, during the live test
of the Azure DevOps Boards tracker template in `ai-agents/skills/setup-factory/`.

## Cause

`azext_devops/devops_sdk/client.py` sets `self._force_msa_pass_through = True` in `Client.__init__`.
The extension then sends `X-VSS-ForceMsaPassThrough: true` on every request. With that header, Azure
DevOps resolves the MSA as an account outside the organization's tenant, and refuses it. No setting or
environment variable turns the header off. `az rest` calls do not send it, so they work with the same
sign-in.

## Confirm it

1. Sign in to the organization's tenant. Find the tenant from the organization's
   `x-vss-resourcetenant` response header:

   ```bash
   curl -s -o /dev/null -D - https://dev.azure.com/<org>/_apis/connectionData | grep -i x-vss-resourcetenant
   az login --use-device-code --allow-no-subscriptions --tenant <tenant-id>
   ```

   If the tenant requires multi-factor authentication, a sign-in without `--tenant` saves no account
   for it.

2. Check that the token comes from a personal account: its `idp` claim is `live.com`.

   ```bash
   az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv |
       cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null | grep -o '"idp":"[^"]*"'
   ```

3. Send the same request with and without the header. 200 without it and 401 with it confirms the
   cause.

   ```bash
   T=$(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)
   curl -s -o /dev/null -w '%{http_code}\n' -X OPTIONS -H "Authorization: Bearer $T" "https://dev.azure.com/<org>/_apis"
   curl -s -o /dev/null -w '%{http_code}\n' -X OPTIONS -H "Authorization: Bearer $T" -H "X-VSS-ForceMsaPassThrough: true" "https://dev.azure.com/<org>/_apis"
   unset T
   ```

## Patch the extension

The patch changes one value in the installed extension and keeps the original file as
`client.py.orig`. It applies to this machine's copy only.

Bash:

```bash
f="$(az extension show --name azure-devops --query path -o tsv)/azext_devops/devops_sdk/client.py"
cp --update=none "$f" "$f.orig"
sed -i 's/self\._force_msa_pass_through = True/self._force_msa_pass_through = False/' "$f"
grep -n '_force_msa_pass_through = ' "$f"
```

PowerShell:

```powershell
$f = Join-Path (az extension show --name azure-devops --query path -o tsv) 'azext_devops/devops_sdk/client.py'
if (-not (Test-Path "$f.orig")) { Copy-Item $f "$f.orig" }
(Get-Content $f -Raw) -replace 'self\._force_msa_pass_through = True', 'self._force_msa_pass_through = False' |
    Set-Content $f -NoNewline
(Select-String -Path $f -Pattern '_force_msa_pass_through = ').Line
```

The last command must show `self._force_msa_pass_through = False`.

Check it:

```bash
az devops project list --organization https://dev.azure.com/<org>/ --query 'value[].name' -o tsv
```

## Undo it

To undo it, copy `client.py.orig` back over `client.py`.

Reinstalling the extension (`az extension remove`, then `az extension add`) replaces its folder, so
the patch and `client.py.orig` are both gone. After `az extension update`, check the value again with
the last command of the patch.

## Other ways round it

- Sign in with a work or school account of the organization's tenant. It is not a personal account,
  so the header does not change how Azure DevOps resolves it.
- Use `az rest` with `--resource 499b84ac-1321-427f-aa17-267ca6975798` for the calls you need.
- A personal access token (`az devops login --organization <org>`) may avoid it. This was not tested.

## Upstream

There was no matching issue in `Azure/azure-devops-cli-extension` in December 2026, and 1.0.13 still
hardcodes the value. That repository takes bug reports on Developer Community, not GitHub issues. When
a fixed version is out, remove the patch and this page.
