terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azuredevops = {
      source  = "microsoft/azuredevops"
      version = "~> 1.1"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.47"
    }
  }
}

provider "azuredevops" {
  org_service_url = var.ado_org_service_url
  # Authenticate via AZDO_PERSONAL_ACCESS_TOKEN or Azure CLI / OIDC in CI
}

provider "azuread" {
  # Authenticate via Azure CLI / Service Principal / OIDC
}
