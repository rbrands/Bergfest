@description('Name of the existing Key Vault.')
param keyVaultName string

@description('Managed identity principal ID that needs access to the app-specific secrets.')
param principalId string

@description('Existing app-specific Key Vault secret names.')
param secretNames array

var keyVaultSecretsUserRoleDefinitionId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  '4633458b-17de-408a-b874-0445c86b69e6'
)

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
}

resource secrets 'Microsoft.KeyVault/vaults/secrets@2023-07-01' existing = [
  for secretName in secretNames: {
    parent: keyVault
    name: secretName
  }
]

resource roleAssignments 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for (secretName, index) in secretNames: {
    name: guid(
      secrets[index].id,
      principalId,
      keyVaultSecretsUserRoleDefinitionId
    )
    scope: secrets[index]
    properties: {
      principalId: principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: keyVaultSecretsUserRoleDefinitionId
    }
  }
]
