#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate registering every case-folding hashtable literal the module assigns to a variable.

.DESCRIPTION
    PowerShell's @{ } and [ordered]@{ } literals build CASE-INSENSITIVE maps (measured on PowerShell 7.7:
    both literals find 'AA' for a key written 'Aa'), while .NET's own constructors —
    [System.Collections.Hashtable]::new(), [System.Collections.Specialized.OrderedDictionary]::new(), and the
    Generic Dictionary/HashSet — are case-ORDINAL (measured likewise). A UID and a code are case-exact in a
    DHIS2 object's own equality (typedEquals, BaseIdentifiableObject.java:547-548), so a UID- or code-keyed
    literal silently folds two distinct keys onto one entry. Maps keyed by ids or codes are therefore built through
    [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal) (an ordered one through
    [System.Collections.Specialized.OrderedDictionary]::new(...), keeping insertion order) or a Generic
    collection with an explicit comparer; maps whose case-insensitivity is correct (fixed field names,
    name-keyed lookups) or tolerated (audited elsewhere) stand registered below, each entry recording the
    nature of its keys. Which category a line carries is the judgement of whoever registers the map, made
    once against the legend below; the gate checks only that the line names one of the categories there,
    never the judgement itself.

    The gate parses every Private/ and Public/ source file's abstract syntax tree (AST) and reports every
    @{ } or [ordered]@{ }
    literal assigned to a variable that is not in the registry, and every registry entry no literal matches
    (a stale entry means the map was converted or removed, and the review that conversion deserves has not
    happened). Reverting a converted map to a literal lands it back in the unregistered set, so the gate
    fails the regression too. Literal hashtables used inline — as an argument to a call, an element of an
    array, a returned shape — are outside the gate: they are data shapes handed to a consumer, and the gate
    governs maps a statement assigns to a variable, where lookups by key can follow, including a typed
    assignment, a parameter default, and a parameter default wrapped in parentheses. A literal reached
    through an if or switch expression, or assigned to a member or index, is not observed by it. A chained
    assignment ($a = $b = @{ }) is observed, attributed to the inner target ($b), which keeps the scan
    fail-safe.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/MapHygiene.Tests.ps1
#>

$ErrorActionPreference = 'Stop'

Describe 'Case-insensitive map hygiene' {
    BeforeAll {
        $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
        # One line per registered literal site: file | enclosing function | variable | keys-are.
        # keys-are: shape    = fixed field/property names of a metadata or report shape
        #           typename = DHIS2 type names from the module's own fixed type tables
        #           handle   = a token this module mints or curates, written and read from one fixed source
        #           name     = name strings, resolved case-insensitively on purpose for human-authored spellings;
        #                      DHIS2's own name rules are per type — program rules reject a same-program name
        #                      twin ignoring case (E4057, ProgramRuleObjectBundleHook.java:59-63)
        #           query    = DHIS2 API query/filter parameter names
        #           splat    = a table splatted into a cmdlet call (its keys are parameter names)
        #           path     = file paths
        #           locale   = locale codes
        #           deferred = keyed by DHIS2 ids, codes or usernames (case-sensitive strings); the fold is a
        #                      known open defect on that map, recorded here so it is neither hidden nor restated
        $script:Registry = @'
Private/AntibioticGeneration.ps1|(top-level)|script:NeoIPCAntibioticGroupSet|handle
Private/AntibioticGeneration.ps1|Get-NeoIPCAntibioticTranslatableValues|m|shape
Private/DataDictionary.ps1|(top-level)|script:NeoIPCDataTypeMap|typename
Private/DataDictionary.ps1|Get-NeoIPCDataDictionaryAboutRow|pairs|shape
Private/DHIS2Http.ps1|Get-NeoIPCDhis2StatusCode|invokeParams|splat
Private/DHIS2Http.ps1|Invoke-NeoIPCDhis2Delete|invokeParams|splat
Private/DHIS2Http.ps1|Invoke-NeoIPCDhis2Get|invokeParams|splat
Private/DHIS2Http.ps1|Invoke-NeoIPCDhis2Patch|invokeParams|splat
Private/DHIS2Http.ps1|Invoke-NeoIPCDhis2Post|invokeParams|splat
Private/DHIS2Http.ps1|Invoke-NeoIPCDhis2Put|invokeParams|splat
Private/InfectiousAgentReportingGroupValidation.ps1|(top-level)|script:NeoIPCReportingGroupPlaceKeys|handle
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCInfectiousAgentClassificationRow|attributes|name
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCInfectiousAgentClassificationRow|row|shape
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCPo4aYamlDocument|languageOptions|handle
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCReportingGroupMemberFinding|locationOfConcept|handle
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCReportingGroupTranslationFinding|labels|handle
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCReportingGroupTranslationFinding|placeOf|handle
Private/InfectiousAgentReportingGroupValidation.ps1|Resolve-NeoIPCReportingGroupPlacement|resolved|handle
Private/InfectiousAgentValidation.ps1|(top-level)|script:NeoIPCFrozenInfectiousAgentCsvSha256|path
Private/InfectiousAgentValidation.ps1|(top-level)|script:NeoIPCInfectiousAgentRecordNumberKeys|handle
Private/InfectiousAgentValidation.ps1|Get-NeoIPCChangelogSection|section|shape
Private/InfectiousAgentValidation.ps1|Get-NeoIPCInfectiousAgentKeyFinding|allowedKeys|handle
Private/InfectiousAgentValidation.ps1|Get-NeoIPCInfectiousAgentKeyFinding|placeNames|handle
Private/Metadata.ps1|Convert-NeoIPCSharing|entry|shape
Private/Metadata.ps1|Convert-NeoIPCSharing|result|shape
Private/Metadata.ps1|ConvertFrom-NeoIPCMetadataPackage|extracted|typename
Private/Metadata.ps1|ConvertFrom-NeoIPCMetadataPackage|result|typename
Private/Metadata.ps1|ConvertFrom-NeoIPCMetadataRow|obj|shape
Private/Metadata.ps1|ConvertFrom-NeoIPCMetadataRow|sub|shape
Private/Metadata.ps1|ConvertTo-NeoIPCMetadataPackage|fkByType|typename
Private/Metadata.ps1|ConvertTo-NeoIPCMetadataPackage|objectsByType|typename
Private/Metadata.ps1|ConvertTo-NeoIPCMetadataPackage|pkg|typename
Private/Metadata.ps1|ConvertTo-NeoIPCMetadataRow|row|shape
Private/Metadata.ps1|ConvertTo-NeoIPCSharingFromProfileSpec|sharing|shape
Private/Metadata.ps1|ConvertTo-NeoIPCSharingProfileSpec|spec|shape
Private/Metadata.ps1|Export-NeoIPCSharingProfile|doc|handle
Private/Metadata.ps1|Import-NeoIPCSharingProfile|byKey|handle
Private/Metadata.ps1|Import-NeoIPCSharingProfile|script:NeoIPCSharingProfiles|shape
Private/Metadata.ps1|Initialize-NeoIPCSharingProfileFromPackage|byKey|handle
Private/Metadata.ps1|Initialize-NeoIPCSharingProfileFromPackage|script:NeoIPCSharingProfiles|shape
Private/Metadata.ps1|Read-NeoIPCMetadataCsv|row|shape
Private/MetadataAssembly.ps1|Add-NeoIPCGeneratedMetadata|ontologyArgs|splat
Private/MetadataAssembly.ps1|Add-NeoIPCGeneratedMetadata|salvaged|shape
Private/MetadataAssembly.ps1|Add-NeoIPCGeneratedOptionMetadata|ontologyArgs|splat
Private/MetadataAssembly.ps1|Add-NeoIPCGeneratedOptionMetadata|splices|typename
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership|idByCode|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership|memberSet|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership|membership|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserCsv|seen|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserCsv|u|shape
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserGroupMembership|idByUsername|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserGroupMembership|memberSet|deferred
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserGroupMembership|membership|deferred
Private/MetadataAuthoring.ps1|Group-NeoIPCAuthoredAssignment|byUser|deferred
Private/MetadataAuthoring.ps1|Set-NeoIPCGroupMembership|byCode|deferred
Private/MetadataClosure.ps1|(top-level)|script:NeoIPCMetadataMembershipFields|typename
Private/MetadataClosure.ps1|Get-NeoIPCMetadataClosure|pruned|typename
Private/MetadataClosure.ps1|Get-NeoIPCMetadataScopedConfig|retired|typename
Private/MetadataClosure.ps1|Merge-NeoIPCMetadataPackage|merged|typename
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|apiClass|handle
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|paths|path
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|read|path
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|row|shape
Private/MetadataCountry.ps1|Read-NeoIPCWorldBankIncomeHistory|cells|shape
Private/MetadataCountry.ps1|Read-NeoIPCWorldBankIncomeHistory|years|handle
Private/MetadataCountry.ps1|Write-NeoIPCMetadataCountryPlan|before|path
Private/MetadataCountry.ps1|Write-NeoIPCMetadataCountryPlan|written|path
Private/MetadataDeploy.ps1|(top-level)|script:NeoIPCDeployDeletedWith|typename
Private/MetadataDeploy.ps1|(top-level)|script:NeoIPCDeployOwnedChildren|typename
Private/MetadataDeploy.ps1|(top-level)|script:NeoIPCDeployReferenceProperties|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployDeleteOrder|covers|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployDeleteOrder|descending|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployDeleteOrder|refersTo|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployMove|DeleteLive|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployMove|deletedBy|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployMove|held|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployMove|listedBy|typename
Private/MetadataDeploy.ps1|Get-NeoIPCDeployMove|m|shape
Private/MetadataDeploy.ps1|Get-NeoIPCDeployProjection|classes|shape
Private/MetadataDeploy.ps1|Get-NeoIPCDeployProjection|out|shape
Private/MetadataDeploy.ps1|Get-NeoIPCDeployTranslationMap|m|locale
Private/MetadataExpression.ps1|(top-level)|script:NeoIPCMetadataCanonicalFields|typename
Private/MetadataExpression.ps1|(top-level)|script:NeoIPCMetadataExpressionFields|typename
Private/MetadataExpression.ps1|Get-NeoIPCMetadataOwnedId|childArrays|handle
Private/MetadataExpressionFile.ps1|(top-level)|script:NeoIPCMetadataExpressionColumns|shape
Private/MetadataGeneration.ps1|(top-level)|script:NeoIPCResistanceCategoryByFlag|handle
Private/MetadataGeneration.ps1|(top-level)|script:NeoIPCResistanceCategoryName|handle
Private/MetadataGeneration.ps1|(top-level)|script:NeoIPCResistanceDeSuffixByCategory|handle
Private/MetadataGeneration.ps1|Get-NeoIPCPathogenDataElementPlan|sourceSet|handle
Private/MetadataGeneration.ps1|Get-NeoIPCPathogenDataElementPlan|suffixes|handle
Private/MetadataGeneration.ps1|Get-NeoIPCResistanceCodeSet|out|handle
Private/MetadataGeneration.ps1|Get-NeoIPCResistanceCodeSet|sets|handle
Private/MetadataGeneration.ps1|Get-NeoIPCResistanceFlag|effective|handle
Private/MetadataGeneration.ps1|Get-NeoIPCResistanceFlag|Inherited|handle
Private/MetadataGeneration.ps1|Get-NeoIPCResistanceFlag|row|shape
Private/MetadataLive.ps1|Get-NeoIPCMetadataNestedExpansion|byParent|typename
Private/MetadataLive.ps1|Get-NeoIPCMetadataSchemaIndex|entry|shape
Private/MetadataTranslation.ps1|Add-NeoIPCMetadataTranslationToPackage|tokenOrder|handle
Private/MetadataTranslation.ps1|Read-NeoIPCMetadataPoText|cur|shape
Private/MetadataTranslation.ps1|Read-NeoIPCMetadataPoText|cur|shape
Private/MetadataTranslation.ps1|Read-NeoIPCMetadataPoText|cur|shape
Private/MetadataTypeMaps.ps1|(top-level)|script:NeoIPCMetadataIdentifiableBase|typename
Private/MetadataTypeMaps.ps1|(top-level)|script:NeoIPCMetadataTranslatableProperties|shape
Private/MetadataTypeMaps.ps1|(top-level)|script:NeoIPCMetadataTranslationIgnoredTokens|handle
Private/MetadataTypeMaps.ps1|(top-level)|script:NeoIPCMetadataTranslationPriorities|handle
Private/MetadataTypeMaps.ps1|(top-level)|script:NeoIPCMetadataTypeMaps|typename
Private/Onboarding.ps1|(top-level)|script:NeoIPCHospitalCodeParts|handle
Private/PatientRemoval.ps1|ConvertTo-NeoIPCPatientSelection|item|shape
Private/PlayData.ps1|(top-level)|script:NeoIPCPlayDataStageKeyByName|name
Private/PlayData.ps1|ConvertTo-NeoIPCPlayDataPayload|enrObj|shape
Private/PlayData.ps1|ConvertTo-NeoIPCPlayDataPayload|evObj|shape
Private/PlayData.ps1|Get-NeoIPCPlayDataCodeMap|endpoint|splat
Private/PlayData.ps1|Get-NeoIPCPlayDataCodeMap|metaQuery|query
Private/PoHeader.ps1|(top-level)|script:NeoIPCPoLanguageName|locale
Private/PoHeader.ps1|(top-level)|script:NeoIPCPoPluralForms|locale
Private/PoHeader.ps1|Test-NeoIPCPoNonHumanIdentity|script:NeoIPCPoNonHumanIdentities|shape
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|base|query
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|query|query
Private/TrackerDialect.ps1|Get-NeoIPCTrackerDialect|enrollmentNames|handle
Private/TrackerDialect.ps1|Get-NeoIPCTrackerDialect|eventNames|handle
Private/TrackerDialect.ps1|Get-NeoIPCTrackerList|getArgs|splat
Private/TrackerDialect.ps1|Get-NeoIPCTrackerList|q|query
Private/TrackerDialect.ps1|Get-NeoIPCTrackerList|Query|query
Private/TrackerRead.ps1|Get-NeoIPCCoreOwner|query|query
Private/TrackerRead.ps1|Get-NeoIPCCoreProgram|q|query
Private/TrackerRead.ps1|Get-NeoIPCCoreProgram|Query|query
Private/YamlPortability.ps1|(top-level)|script:NeoIPCRYamlResolution|handle
Private/YamlPortability.ps1|(top-level)|script:NeoIPCYaml11Resolution|handle
Private/YamlPortability.ps1|(top-level)|script:NeoIPCYaml12Resolution|handle
Private/YamlPortability.ps1|Get-NeoIPCYamlPortabilityFinding|lastBlock|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|atcMembers|deferred
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|awMembers|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroupSet|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|byCode|deferred
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|opt|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|optionSet|shape
Public/BuildReport.ps1|Get-NeoIPCParameterSnapshot|snapshot|shape
Public/BuildReport.ps1|Write-NeoIPCBuildReport|buildReport|shape
Public/DataElements.ps1|Get-NeoIPCDataElementCodes|getParams|query
Public/Generation.ps1|New-NeoIPCPathogenDataElement|de|shape
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|action|shape
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|rule|shape
Public/Generation.ps1|New-NeoIPCPathogenOptionSet|byCode|deferred
Public/Generation.ps1|New-NeoIPCPathogenOptionSet|opt|shape
Public/Generation.ps1|New-NeoIPCPathogenOptionSet|optionSet|shape
Public/Generation.ps1|New-NeoIPCPathogenRule|action|shape
Public/Generation.ps1|New-NeoIPCPathogenRule|rule|shape
Public/Generation.ps1|New-NeoIPCPathogenVariable|prv|shape
Public/Generation.ps1|New-NeoIPCPathogenVirusRule|rule|shape
Public/Generation.ps1|New-NeoIPCSubstanceDataElement|de|shape
Public/Generation.ps1|New-NeoIPCSubstanceDataElement|refCatCombo|handle
Public/Generation.ps1|New-NeoIPCSubstanceDataElement|refSharing|handle
Public/Generation.ps1|New-NeoIPCSubstanceRule|action|shape
Public/Generation.ps1|New-NeoIPCSubstanceRule|rule|shape
Public/GenerationDiff.ps1|Compare-NeoIPCGeneratedMetadata|changeAllowed|handle
Public/GenerationDiff.ps1|Compare-NeoIPCGeneratedMetadata|changeClass|handle
Public/GenerationDiff.ps1|Compare-NeoIPCGeneratedMetadata|gen|typename
Public/GenerationDiff.ps1|Compare-NeoIPCGeneratedMetadata|ontologyArgs|splat
Public/InfectiousAgents.ps1|Get-NeoIPCInfectiousAgentCodeSet|categories|handle
Public/Metadata.ps1|Import-NeoIPCMetadata|postArgs|splat
Public/Metadata.ps1|Import-NeoIPCMetadata|query|query
Public/Metadata.ps1|New-NeoIPCMetadataPackage|ougMembership|deferred
Public/Metadata.ps1|New-NeoIPCMetadataPackage|ugMembership|deferred
Public/Metadata.ps1|New-NeoIPCMetadataPackage|userArgs|splat
Public/Metadata.ps1|New-NeoIPCMetadataPackage|withManifest|typename
Public/Metadata.ps1|Read-NeoIPCMetadataDirectoryPackage|rows|shape
Public/Metadata.ps1|Test-NeoIPCMetadataExpression|rank|handle
Public/MetadataDeploy.ps1|ConvertTo-Payload|p|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|bodies|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|copyOwned|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|Delete|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|deleteIds|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|deleteLive|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|endpoint|splat
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|final|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|governed|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|keptCount|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|live|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|othersAfter|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|othersBefore|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|pkgById|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|progress|handle
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|query|query
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|r1|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|r2|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|state|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|summary|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|types|typename
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|write|shape
Public/MetadataDeploy.ps1|Deploy-NeoIPCMetadata|written|typename
Public/MetadataVerify.ps1|Add-NeoIPCTranslationDiscrepancy|act|locale
Public/MetadataVerify.ps1|Add-NeoIPCTranslationDiscrepancy|exp|locale
Public/MetadataVerify.ps1|ConvertTo-NeoIPCCanonical|out|shape
Public/MetadataVerify.ps1|Test-NeoIPCMetadataImport|expectedById|typename
Public/MetadataVerify.ps1|Test-NeoIPCMetadataImport|getArgs|splat
Public/MetadataVerify.ps1|Test-NeoIPCMetadataImport|typeObjects|typename
Public/MetadataVerify.ps1|Test-NeoIPCProgramRuleActionServed|getArgs|splat
Public/Onboarding.ps1|New-NeoIPCHospitalCode|values|handle
Public/Onboarding.ps1|Resolve-NeoIPCHospitalCode|fromCode|handle
Public/Onboarding.ps1|Resolve-NeoIPCHospitalCode|given|shape
Public/Onboarding.ps1|Resolve-NeoIPCHospitalCode|merged|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|countryUnit|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|endpoint|splat
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|payload|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|planned|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|planned|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|record|shape
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|why|handle
Public/OrgUnits.ps1|Get-NeoIPCDepartments|endpoint|splat
Public/OrgUnits.ps1|Read-OrgUnitInfo|endpoint|splat
Public/PAT.ps1|Clear-DHIS2PersonalAccessTokens|connection|splat
Public/PAT.ps1|Clear-DHIS2PersonalAccessTokens|removal|shape
Public/PAT.ps1|Read-DHIS2PersonalAccessToken|endpoint|splat
Public/PAT.ps1|Remove-DHIS2PersonalAccessToken|endpoint|splat
Public/PatientRemoval.ps1|Remove-NeoIPCPatient|endpoint|splat
Public/PlayData.ps1|Export-NeoIPCPlayDataCsv|endpoint|splat
Public/PlayData.ps1|Import-NeoIPCPlayData|endpoint|splat
Public/PlayData.ps1|Import-NeoIPCPlayData|query|query
Public/PlayData.ps1|New-NeoIPCPlayDataPackage|endpoint|splat
Public/Regeneration.ps1|Update-NeoIPCGeneratedMetadataDirectory|genArgs|splat
Public/ReportEdition.ps1|Get-NeoIPCReportPreset|parameters|shape
Public/ReportHelpers.ps1|Invoke-WithNeoIPCAuth|saved|handle
Public/Tracker.ps1|Read-EnrolmentInfo|dates|query
Public/Tracker.ps1|Read-EnrolmentInfo|endpoint|splat
Public/Tracker.ps1|Read-EnrolmentInfo|given|shape
Public/Tracker.ps1|Read-EnrolmentInfo|query|query
Public/Tracker.ps1|Read-EventInfo|dates|query
Public/Tracker.ps1|Read-EventInfo|endpoint|splat
Public/Tracker.ps1|Read-EventInfo|given|shape
Public/Tracker.ps1|Read-EventInfo|record|shape
Public/Tracker.ps1|Read-EventInfo|resolvedLists|handle
Public/Tracker.ps1|Read-EventInfo|values|query
Public/Tracker.ps1|Read-PatientInfo|columns|handle
Public/Tracker.ps1|Read-PatientInfo|endpoint|splat
Public/Tracker.ps1|Read-PatientInfo|given|shape
Public/Tracker.ps1|Read-PatientInfo|patient|shape
Public/Tracker.ps1|Read-PatientInfo|query|query
Public/UserInfo.ps1|Read-UserInfo|endpoint|splat
Public/UserRoleMigration.ps1|Update-NeoIPCUserRoleAssignment|endpoint|splat
Public/UserRoleMigration.ps1|Update-NeoIPCUserRoleAssignment|read|splat
'@ -split "`n" | Where-Object { $_ -and $_ -notmatch '^\s*#' }
        $script:Registry = @($script:Registry | ForEach-Object { $_.Trim() })

        # Walk to the variable a hashtable literal is assigned to, if any; literals in any other
        # position are shapes handed to a consumer and outside this gate. A typed assignment
        # ([hashtable]$x = @{ }) carries the conversion on the assignment's left, and a parameter
        # default ([hashtable]$x = @{ } in a param block) hangs the literal off the ParameterAst,
        # its parentheses included — all bind a map to a variable that lookups can follow, so all
        # are observed.
        $script:GetAssignTarget = {
            param($Node)
            $cur = $Node.Parent
            while ($cur -is [System.Management.Automation.Language.ConvertExpressionAst] -or
                   $cur -is [System.Management.Automation.Language.CommandExpressionAst]) { $cur = $cur.Parent }
            # A parenthesized default (param([hashtable]$Q = (@{ }))) wraps its literal in the pipeline the
            # parentheses introduce; that pipeline is unwrapped only inside them, so a literal feeding a
            # command on an assignment's right ($x = @{ } | Get-Foo) stays unattributed — $x receives the
            # command's output, not the literal.
            while ($cur -is [System.Management.Automation.Language.PipelineAst] -and
                   $cur.Parent -is [System.Management.Automation.Language.ParenExpressionAst]) { $cur = $cur.Parent }
            while ($cur -is [System.Management.Automation.Language.ParenExpressionAst]) { $cur = $cur.Parent }
            if ($cur -is [System.Management.Automation.Language.ParameterAst]) { return $cur.Name.VariablePath.UserPath }
            if ($cur -is [System.Management.Automation.Language.AssignmentStatementAst]) {
                $lhs = $cur.Left
                while ($lhs -is [System.Management.Automation.Language.ConvertExpressionAst]) { $lhs = $lhs.Child }
                if ($lhs -is [System.Management.Automation.Language.VariableExpressionAst]) {
                    return $lhs.VariablePath.UserPath
                }
            }
            return $null
        }
        $script:GetEnclosingFunction = {
            param($Node)
            $cur = $Node.Parent
            while ($null -ne $cur) {
                if ($cur -is [System.Management.Automation.Language.FunctionDefinitionAst]) { return $cur.Name }
                $cur = $cur.Parent
            }
            return '(top-level)'
        }
        $script:Observed = [System.Collections.Generic.List[string]]::new()
        $files = @(Get-ChildItem -LiteralPath (Join-Path $ModuleRoot 'Private') -Filter *.ps1 | Sort-Object Name;
                   Get-ChildItem -LiteralPath (Join-Path $ModuleRoot 'Public') -Filter *.ps1 | Sort-Object Name)
        foreach ($f in $files) {
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
            if ($errors.Count -gt 0) { throw "AST hygiene: $($f.Name) does not parse cleanly ($($errors.Count) parse errors)." }
            $rel = ($f.FullName.Substring($ModuleRoot.Length + 1)) -replace '\\', '/'
            $literals = $ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.HashtableAst] }, $true)
            foreach ($lit in $literals) {
                $target = & $script:GetAssignTarget -Node $lit
                if ($null -eq $target) { continue }
                $fn = & $script:GetEnclosingFunction -Node $lit
                $script:Observed.Add(($rel + '|' + $fn + '|' + $target))
            }
        }
    }

    It 'registers every case-folding hashtable literal assigned to a variable in Private/ and Public/' {
        # Ordinal, like every other keyed map this file demands: the comparison against the registry is
        # only as case-exact as these accumulators are.
        $registryKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($line in $script:Registry) {
            $p = $line -split '\|'
            if ($p.Count -ne 4) { throw "Registry line is malformed (want file|function|variable|keys-are): '$line'" }
            if ($p[3] -notin @('shape', 'typename', 'handle', 'name', 'query', 'splat', 'path', 'locale', 'deferred')) {
                throw "Registry line carries an unknown keys-are category: '$line'"
            }
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            if (-not $registryKeys.ContainsKey($k)) { $registryKeys[$k] = 0 }
            $registryKeys[$k]++
        }
        $observedKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $script:Observed) {
            if (-not $observedKeys.ContainsKey($k)) { $observedKeys[$k] = 0 }
            $observedKeys[$k]++
        }
        $unregistered = foreach ($k in $observedKeys.Keys) {
            $have = if ($registryKeys.ContainsKey($k)) { $registryKeys[$k] } else { 0 }
            if ($observedKeys[$k] -ne $have) { "$k ($($observedKeys[$k]) literal(s), $($have) registered)" }
        }
        @($unregistered) | Should -Be @() -Because (@'
a case-folding @{ } or [ordered]@{ } map assigned to a variable must either be built with an explicit
StringComparer (ids and codes: Ordinal; names that fold by DHIS2's own rule: OrdinalIgnoreCase) or stand
registered in this test with what its keys are — the count registered must equal the count observed, so
converting one literal of a repeated site takes its registry line with it. Registered maps whose keys ARE
ids or codes carry the 'deferred' category, which records their fold as a known open defect rather than
hiding it.
'@.Trim() -replace "`r`n|`n", ' ')
    }

    It 'drops the registry entry when a literal is converted or removed' {
        $observedKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $script:Observed) {
            if (-not $observedKeys.ContainsKey($k)) { $observedKeys[$k] = 0 }
            $observedKeys[$k]++
        }
        $stale = foreach ($line in $script:Registry) {
            $p = $line -split '\|'
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            $have = if ($observedKeys.ContainsKey($k)) { $observedKeys[$k] } else { 0 }
            if ($have -lt 1) { $line }
        }
        # A stale entry means the map became an explicit-comparer construction or was deleted: the entry
        # leaves the registry in the same commit, so the review a conversion deserves cannot be skipped.
        @($stale) | Should -Be @()
    }

    It 'attributes a parenthesized parameter default and keeps pipeline and command literals unattributed' {
        # A default written ([hashtable]$Q = (@{ })) hides its literal behind the pipeline the parentheses
        # introduce, so the scan unwraps a pipeline only inside those parentheses: a literal feeding a command
        # on an assignment's right ($x = @{ } | Get-Member) must stay unattributed, because $x receives the
        # command's output, not the literal.
        $src = Join-Path $TestDrive 'walker-shapes.ps1'
        @(
            'function Set-WalkerProbeParens { param([hashtable]$Q = (@{})) }'
            'function Set-WalkerProbePlain { param([hashtable]$Q = @{}) }'
            'function Set-WalkerProbePipe { $x = @{} | Get-Member }'
            'function Set-WalkerProbeArg { Write-Host @{} }'
        ) | Set-Content -LiteralPath $src
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0
        $hits = @($ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.HashtableAst] }, $true) |
            ForEach-Object {
                $t = & $script:GetAssignTarget -Node $_
                if ($null -eq $t) { return }
                (& $script:GetEnclosingFunction -Node $_) + '|' + $t
            })
        @($hits | Where-Object { $_ -ceq 'Set-WalkerProbeParens|Q' }).Count | Should -Be 1
        @($hits | Where-Object { $_ -ceq 'Set-WalkerProbePlain|Q' }).Count | Should -Be 1
        @($hits | Where-Object { $_ -ceq 'Set-WalkerProbePipe|x' }).Count | Should -Be 0
        @($hits | Where-Object { $_ -ceq 'Set-WalkerProbeArg|x' }).Count | Should -Be 0
    }
}
