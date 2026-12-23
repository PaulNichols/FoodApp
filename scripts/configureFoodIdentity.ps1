# Run once with a personal Azure CLI session and GitHub administration access.
#Requires -Version 7.4
param(
  [Parameter(Mandatory)][string]$SubscriptionId,
  [Parameter(Mandatory)][string]$ResourceGroup,
  [Parameter(Mandatory)][string]$AccountName,
  [Parameter(Mandatory)][string]$Deployment
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$repo = 'PaulNichols/FoodApp'
$subject = "repo:${repo}:ref:refs/heads/main"
$identityName = 'id-foodapp-analysis'
$roleName = 'FoodApp model response creator'
$action = 'Microsoft.CognitiveServices/accounts/OpenAI/responses/write'
$sub = az account show --only-show-errors --output json | ConvertFrom-Json
if ($sub.id -ne $SubscriptionId -or $sub.state -ne 'Enabled') { throw 'Select the intended subscription first.' }
$scope = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup"
$account = az cognitiveservices account show --name $AccountName --resource-group $ResourceGroup --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json
$endpoint = $account.properties.endpoint.TrimEnd('/')
if ($endpoint -notmatch '^https://[a-z0-9-]+\.openai\.azure\.com$') { throw 'Expected an Azure OpenAI endpoint.' }
$model = az cognitiveservices account deployment show --name $AccountName --resource-group $ResourceGroup --deployment-name $Deployment --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json
if ($model.properties.provisioningState -ne 'Succeeded') { throw 'Model deployment is unavailable.' }

$identity = az identity list --resource-group $ResourceGroup --subscription $SubscriptionId --query "[?name=='$identityName']" --only-show-errors --output json | ConvertFrom-Json
if (!$identity) {
  $identity = az identity create --name $identityName --resource-group $ResourceGroup --location $account.location --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json
}
$issuer = 'https://token.actions.githubusercontent.com'
$audience = 'api://AzureADTokenExchange'
$trust = @(az identity federated-credential list --resource-group $ResourceGroup --identity-name $identityName --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json)
if (!$trust.Count) {
  az identity federated-credential create --name foodapp-main --identity-name $identityName --resource-group $ResourceGroup --subscription $SubscriptionId --issuer $issuer --subject $subject --audiences $audience --only-show-errors --output none
} elseif ($trust.Count -ne 1 -or $trust[0].subject -cne $subject -or $trust[0].issuer -cne $issuer -or ($trust[0].audiences -join ',') -cne $audience) {
  throw 'Unexpected federation settings. Review the identity before proceeding.'
}

# The standard OpenAI User role also grants access to other operations and data.
$role = az role definition list --name $roleName --scope $scope --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json
if (!$role) {
  $definition = @{
    Name = $roleName
    IsCustom = $true
    Description = 'Allow FoodApp to create model responses without reading stored data.'
    Actions = @()
    DataActions = @($action)
    AssignableScopes = @($scope)
  }
  $file = New-TemporaryFile
  try {
    $definition | ConvertTo-Json | Set-Content -LiteralPath $file.FullName -Encoding utf8NoBOM
    $role = az role definition create --role-definition $file.FullName --subscription $SubscriptionId --only-show-errors --output json | ConvertFrom-Json
  } finally {
    Remove-Item -LiteralPath $file.FullName
  }
}
if ($role.permissions.Count -ne 1 -or $role.permissions[0].actions.Count -or ($role.permissions[0].dataActions -join ',') -ne $action) {
  throw 'Unexpected role permissions.'
}
$principal = $identity.principalId
$assignments = @(az role assignment list --scope $account.id --subscription $SubscriptionId --query "[?principalId=='$principal']" --only-show-errors --output json | ConvertFrom-Json)
if (!$assignments.Count) {
  az role assignment create --assignee-object-id $principal --assignee-principal-type ServicePrincipal --role $role.name --scope $account.id --subscription $SubscriptionId --only-show-errors --output none
} elseif ($assignments.Count -ne 1 -or $assignments[0].roleDefinitionId -ne $role.id) {
  throw 'Unexpected role assignment.'
}

# Keep identifiers out of public logs. GitHub issues a short-lived token at run time.
$sub.tenantId | gh secret set FOOD_AZURE_TENANT_ID --repo $repo
$identity.clientId | gh secret set FOOD_AZURE_CLIENT_ID --repo $repo
$endpoint | gh secret set FOOD_AZURE_ENDPOINT --repo $repo
$Deployment | gh secret set FOOD_AZURE_DEPLOYMENT --repo $repo
