<#
.SYNOPSIS
    Creates Azure DevOps Service Hook webhook subscriptions for TOPdesk PR validation
    and automatic ticket cancellation upon PR abandonment (FR-09, FR-10, FR-11).
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$OrganizationUrl, # e.g. https://dev.azure.com/your-org

    [Parameter(Mandatory = $true)]
    [string]$ProjectId,       # GUID of the Azure DevOps project

    [Parameter(Mandatory = $true)]
    [string]$RepositoryId,    # GUID of the onboarded application IaC monorepo

    [Parameter(Mandatory = $true)]
    [string]$FunctionBaseUrl, # e.g. https://func-mcp-topdesk.azurewebsites.net

    [Parameter(Mandatory = $true)]
    [string]$FunctionKey,

    [Parameter(Mandatory = $true)]
    [string]$WebhookSecret,

    [Parameter(Mandatory = $true)]
    [string]$AdoPat
)

$ErrorActionPreference = "Stop"

$basicAuth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$AdoPat"))
$headers = @{
    Authorization  = "Basic $basicAuth"
    "Content-Type" = "application/json"
}

$subscriptionsUri = "$($OrganizationUrl.TrimEnd('/'))/_apis/hooks/subscriptions?api-version=7.1"

function New-AdoWebhookSubscription {
    param(
        [string]$EventType,
        [string]$EndpointPath,
        [hashtable]$PublisherInputs
    )

    $targetUrl = "$($FunctionBaseUrl.TrimEnd('/'))/api/$EndpointPath`?code=$FunctionKey"
    $body = @{
        publisherId      = "tfs"
        eventType        = $EventType
        resourceVersion  = "1.0"
        consumerId       = "webHooks"
        consumerActionId = "httpRequest"
        publisherInputs  = $PublisherInputs
        consumerInputs   = @{
            url         = $targetUrl
            httpHeaders = "X-MCP-Webhook-Secret:$WebhookSecret"
        }
    } | ConvertTo-Json -Depth 6

    Write-Host "Registering Service Hook for event '$EventType' -> $EndpointPath ..."
    $resp = Invoke-RestMethod -Method Post -Uri $subscriptionsUri -Headers $headers -Body $body
    Write-Host "Created subscription ID: $($resp.id)"
}

# 1. PR Created -> Validate TOPdesk ticket & bind 1:1
New-AdoWebhookSubscription `
    -EventType "git.pullrequest.created" `
    -EndpointPath "pr-ticket-check" `
    -PublisherInputs @{
        projectId  = $ProjectId
        repository = $RepositoryId
    }

# 2. PR Updated (push/title/description edit) -> Re-validate TOPdesk ticket
New-AdoWebhookSubscription `
    -EventType "git.pullrequest.updated" `
    -EndpointPath "pr-ticket-check" `
    -PublisherInputs @{
        projectId  = $ProjectId
        repository = $RepositoryId
    }

# 3. PR Abandoned -> Cancel bound TOPdesk ticket (FR-11 / AC-08)
New-AdoWebhookSubscription `
    -EventType "git.pullrequest.updated" `
    -EndpointPath "pr-abandoned" `
    -PublisherInputs @{
        projectId          = $ProjectId
        repository         = $RepositoryId
        notificationType   = "StatusChangedNotification"
    }
