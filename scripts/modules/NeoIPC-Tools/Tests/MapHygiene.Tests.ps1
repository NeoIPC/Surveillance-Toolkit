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

    A second registry governs the other side of the same defect: comparisons. The same AST walk reports every
    -eq, -ne, -in, -notin, -contains or -notcontains (the case-insensitive and the case-exact form alike) that
    compares a variable whose name ends in Code, Uid or Id. PowerShell's -eq/-ne/-in/-contains fold case; a
    DHIS2 UID or code is case-exact (typedEquals, BaseIdentifiableObject.java:547-548), so a comparison on a
    key folds two distinct keys onto one match. Each observed comparison stands registered below,
    file | enclosing function | variable | nature; nature: key    = the other operand is a DHIS2 UID or code,
    the comparison MUST use the case-exact -c form (-ceq, -cne, -cin, -cnotin, -ccontains, -cnotcontains);
    null  = a comparison with a literal $null operand, a null test in which no key is involved;
    number = the variable holds a number (an HTTP or process exit status, a CompareOrdinal result) — the name
    ends in Code by sound, not by key. Which nature a site carries is the judgement of whoever registers it,
    made once against the legend; the gate checks only that the line names one of the natures there. An
    unregistered comparison fails, a stale entry fails, and a key site comparing with the case-insensitive
    form fails, so converting a comparison or reverting it cannot skip the review. The scan reaches a
    comparison only where a key-named variable stands as an operand: a key held in a differently named
    variable, or compared as a property access or expression alone, escapes it — the naming heuristic is the
    scan's floor, not its ceiling. It also sees only the operators named above: a key matched with -like or
    -match, by a switch case label or the ordering operators, in the simplified Where-Object comparison
    syntax, or through case-insensitive collection membership (ContainsKey, Contains) is outside what this
    registry governs.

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
Private/InfectiousAgentPrint.ps1|(top-level)|script:NeoIPCPrintTree|shape
Private/InfectiousAgentPrint.ps1|Read-NeoIPCInfectiousAgentPrintSource|script:NeoIPCPrintTree|shape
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
Private/MetadataAuthoring.ps1|ConvertFrom-NeoIPCAuthoredUserCsv|u|shape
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
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|awMembers|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroup|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntibioticOptionGroupSet|obj|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|opt|shape
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|optionSet|shape
Public/Auth.ps1|Resolve-NeoIPCAuth|server|splat
Public/BuildReport.ps1|Get-NeoIPCParameterSnapshot|snapshot|shape
Public/BuildReport.ps1|Write-NeoIPCBuildReport|buildReport|shape
Public/DataElements.ps1|Get-NeoIPCDataElementCodes|getParams|query
Public/EnvironmentScoping.ps1|Use-ScopedEnvironment|helperSaved|handle
Public/Generation.ps1|New-NeoIPCPathogenDataElement|de|shape
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|action|shape
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|rule|shape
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
Public/RecordedOptionCodes.ps1|Find-NeoIPCUnresolvedOptionValue|endpoint|splat
Public/RecordedOptionCodes.ps1|Remove-NeoIPCUnlistedOption|endpoint|splat
Public/RecordedOptionCodes.ps1|Update-NeoIPCRecordedOptionCode|endpoint|splat
Public/Regeneration.ps1|Update-NeoIPCGeneratedMetadataDirectory|genArgs|splat
Public/ReportEdition.ps1|Get-NeoIPCReportPreset|parameters|shape
Public/ReportEdition.ps1|Resolve-NeoIPCReferenceEditionDoi|dois|handle
Public/ReportEdition.ps1|Resolve-NeoIPCReferenceEditionDoi|given|handle
Public/ReportHelpers.ps1|Invoke-WithNeoIPCAuth|scoped|handle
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

        # One line per observed comparison site: file | enclosing function | key-named variable | nature.
        # See the legend in the .DESCRIPTION above.
        $script:ComparisonRegistry = @'
Private/DataDictionary.ps1|Get-NeoIPCSectionName|DataElementId|key
Private/DataDictionary.ps1|Get-NeoIPCDataDictionaryProgramStage|programId|key
Private/DatasetText.ps1|Read-NeoIPCDatasetText|exitCode|number
Private/DHIS2Http.ps1|Get-NeoIPCDhis2TokenHint|StatusCode|number
Private/DHIS2Http.ps1|New-NeoIPCDhis2HttpError|StatusCode|number
Private/InfectiousAgentReportingGroupValidation.ps1|Get-NeoIPCReportingGroupStructureFinding|conceptId|null
Private/InfectiousAgentValidation.ps1|Get-NeoIPCInfectiousAgentUidFinding|script:NeoIPCPathogenOptionSetUid|key
Private/Metadata.ps1|Get-NeoIPCRetiredRuleShape|DeployedUid|key
Private/MetadataClosure.ps1|Get-NeoIPCMetadataClosure|SeedCode|key
Private/MetadataCountry.ps1|Read-NeoIPCWorldBankIncomeHistory|Code|key
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|Code|key
Private/MetadataCountry.ps1|Get-NeoIPCMetadataCountryPlan|Code|key
Private/MetadataTranslation.ps1|Test-NeoIPCAntibioticTranslationExcluded|Code|key
Private/MetadataTranslation.ps1|Test-NeoIPCAntibioticTranslationExcluded|Code|key
Private/OrgUnits.ps1|Get-NeoIPCOrgUnitGroupCode|GroupSetCode|key
Private/OrgUnits.ps1|Find-NeoIPCOrgUnitAncestor|GroupCode|key
Private/PatientRemoval.ps1|ConvertTo-NeoIPCPatientRecord|PatientIdAttributeId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|TrackedEntityTypeId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|ProgramId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|DepartmentId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|DepartmentId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|ProgramId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|DepartmentId|key
Private/PatientRemoval.ps1|Resolve-NeoIPCPatientMatch|DepartmentId|key
Private/PatientRemoval.ps1|ConvertFrom-NeoIPCTrackerImportResponse|StatusCode|null
Private/RecordedOptionCodes.ps1|Assert-NeoIPCCoreEvent|ProgramId|key
Private/RecordedOptionCodes.ps1|Assert-NeoIPCCoreEvent|ProgramStageId|key
Private/RecordedOptionCodes.ps1|Get-NeoIPCCompleteTrackedEntityList|ProgramId|key
Private/RecordedOptionCodes.ps1|Get-NeoIPCCompleteTrackedEntityList|ProgramId|key
Private/RecordedOptionCodes.ps1|Get-NeoIPCEventSnapshot|ProgramId|key
Private/RecordedOptionCodes.ps1|ConvertFrom-NeoIPCTrackerEventImportResponse|StatusCode|null
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|TrackedEntityTypeId|key
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|OrgUnitId|key
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|OrgUnitId|key
Private/TrackerDialect.ps1|Get-NeoIPCTrackedEntityList|AttributeId|key
Private/TrackerRead.ps1|Get-NeoIPCCoreOwner|ProgramId|key
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|OptionSetCode|key
Public/AntibioticGeneration.ps1|New-NeoIPCAntimicrobialOptionSet|existingOsUid|key
Public/Generation.ps1|New-NeoIPCPathogenOptionSet|OptionSetCode|key
Public/Generation.ps1|New-NeoIPCPathogenOptionSet|existingOsUid|key
Public/Generation.ps1|New-NeoIPCPathogenVariable|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenRule|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingVariable|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenFieldGatingRule|targetId|key
Public/Generation.ps1|New-NeoIPCPathogenVirusVariable|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenVirusRule|ProgramCode|key
Public/Generation.ps1|New-NeoIPCPathogenVirusRule|deployedRuleId|key
Public/Generation.ps1|New-NeoIPCSubstanceVariable|ProgramCode|key
Public/Generation.ps1|New-NeoIPCSubstanceRule|ProgramCode|key
Public/Generation.ps1|New-NeoIPCSubstanceRule|targetId|key
Public/GenerationDiff.ps1|Test-NeoIPCDiffAbxOption|genAbxOsId|key
Public/GenerationDiff.ps1|Compare-NeoIPCGeneratedMetadata|genCode|key
Public/Metadata.ps1|Read-NeoIPCMetadataDirectoryPackage|expectedUid|key
Public/Metadata.ps1|Read-NeoIPCMetadataDirectoryPackage|retiredRuleId|key
Public/Metadata.ps1|New-NeoIPCMetadataPackage|script:NeoIPCDhis2SuperuserRoleUid|key
Public/Metadata.ps1|New-NeoIPCMetadataPackage|rId|key
Public/Metadata.ps1|New-NeoIPCMetadataPackage|rId|key
Public/MetadataDeploy.ps1|Test-RefusedStatus|Code|null
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|HospitalCode|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|CountryCode|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|CountryCode|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|countryId|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|groupCode|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|groupCode|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|countryId|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|programId|key
Public/OnboardingOrgUnits.ps1|Add-NeoIPCPartnerSite|countryId|key
Public/OrgUnits.ps1|Read-OrgUnitInfo|CountryCode|key
Public/OrgUnits.ps1|Read-OrgUnitInfo|byCode|number
Public/PAT.ps1|Read-DHIS2PersonalAccessToken|meId|key
Public/PatientRemoval.ps1|Remove-NeoIPCPatient|OrgUnitCode|key
Public/PatientRemoval.ps1|Remove-NeoIPCPatient|statedId|key
Public/ReportEdition.ps1|Get-NeoIPCReferenceDatasetDepartmentCount|exitCode|number
Public/ReportEdition.ps1|Get-NeoIPCReferenceDatasetDepartmentCount|exitCode|number
Public/ReportEdition.ps1|Get-NeoIPCReferenceDatasetDepartmentCount|exitCode|number
Public/ReportEdition.ps1|Get-NeoIPCReferenceDatasetDepartmentCount|exitCode|number
Public/ReportEdition.ps1|Get-NeoIPCReferenceDatasetDepartmentCount|exitCode|number
Public/ReportHelpers.ps1|Invoke-QuartoRender|exitCode|number
Public/ReportHelpers.ps1|Invoke-QuartoRender|exitCode|number
Public/ReportHelpers.ps1|Invoke-Rscript|exitCode|number
Public/ReportHelpers.ps1|Invoke-Rscript|exitCode|number
Public/Tracker.ps1|Read-PatientInfo|programId|key
Public/Tracker.ps1|Read-PatientInfo|programId|key
Public/Tracker.ps1|Read-PatientInfo|programId|key
Public/Tracker.ps1|Read-EnrolmentInfo|programId|key
Public/Tracker.ps1|Read-EnrolmentInfo|programId|key
Public/Tracker.ps1|Read-EventInfo|programId|key
'@ -split "`n" | Where-Object { $_ -and $_ -notmatch '^\s*#' }
        $script:ComparisonRegistry = @($script:ComparisonRegistry | ForEach-Object { $_.Trim() })

        # The parser reports -eq as Ieq and -ceq as Ceq (measured on PowerShell 7.7); both forms are observed,
        # so reverting one case-exact comparison to its folding form lands back on a registered site.
        $script:ComparisonOperators = @('Ieq', 'Ine', 'Iin', 'Inotin', 'Icontains', 'Inotcontains',
                                        'Ceq', 'Cne', 'Cin', 'Cnotin', 'Ccontains', 'Cnotcontains')
        $script:ComparisonObserved = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $files) {
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
            $rel = ($f.FullName.Substring($ModuleRoot.Length + 1)) -replace '\\', '/'
            foreach ($bin in $ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.BinaryExpressionAst] }, $true)) {
                if ($script:ComparisonOperators -notcontains [string]$bin.Operator) { continue }
                $var = $null
                foreach ($side in @($bin.Right, $bin.Left)) {
                    if ($side -is [System.Management.Automation.Language.VariableExpressionAst] -and
                        $side.VariablePath.UserPath -cmatch '(Uid|Id|Code)$') { $var = $side.VariablePath.UserPath; break }
                }
                if ($null -eq $var) { continue }
                $fn = & $script:GetEnclosingFunction -Node $bin
                $script:ComparisonObserved.Add(($rel + '|' + $fn + '|' + $var + '|' + [string]$bin.Operator))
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
            if ($p[3] -notin @('shape', 'typename', 'handle', 'name', 'query', 'splat', 'path', 'locale')) {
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
converting one literal of a repeated site takes its registry line with it.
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

    It 'registers every comparison the scan sees on a key-named variable and keeps each case-exact' {
        $registryKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        $keyGroups = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($line in $script:ComparisonRegistry) {
            $p = $line -split '\|'
            if ($p.Count -ne 4) { throw "Comparison registry line is malformed (want file|function|variable|nature): '$line'" }
            if ($p[3] -notin @('key', 'null', 'number')) {
                throw "Comparison registry line carries an unknown nature: '$line'"
            }
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            if (-not $registryKeys.ContainsKey($k)) { $registryKeys[$k] = 0 }
            $registryKeys[$k]++
            if ($p[3] -eq 'key') { [void]$keyGroups.Add($k) }
        }
        $observedKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        $observedSites = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($entry in $script:ComparisonObserved) {
            $p = $entry -split '\|'
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            if (-not $observedKeys.ContainsKey($k)) {
                $observedKeys[$k] = 0
                $observedSites[$k] = [System.Collections.Generic.List[string]]::new()
            }
            $observedKeys[$k]++
            $observedSites[$k].Add($p[3])
        }
        $failures = foreach ($k in $observedKeys.Keys) {
            $have = if ($registryKeys.ContainsKey($k)) { $registryKeys[$k] } else { 0 }
            if ($observedKeys[$k] -ne $have) { "$k ($($observedKeys[$k]) comparison(s), $($have) registered)" }
        }
        # Every registered key group demands the case-exact form for its comparisons: any case-insensitive
        # observation at such a group is a violation, wherever else that group's lines registered.
        $foldedFailures = foreach ($k in $keyGroups) {
            $ops = if ($observedSites.ContainsKey($k)) { $observedSites[$k] } else { @() }
            if (@(@($ops) | Where-Object { $_ -clike 'I*' }).Count -gt 0) {
                "$k (comparison uses the case-insensitive form; a DHIS2 UID or code is case-exact)"
            }
        }
        @(@($failures) + @($foldedFailures)) | Should -Be @() -Because (@'
a comparison of a variable whose name ends in Code, Uid or Id must stand registered with what its other
operand is; where that operand is a DHIS2 UID or code (nature key), the comparison must use the case-exact
-c form, because DHIS2 compares UIDs and codes case-sensitively (typedEquals,
BaseIdentifiableObject.java:547-548) and the case-insensitive form folds two distinct keys onto one match.
'@.Trim() -replace "`r`n|`n", ' ')
    }

    It 'drops the comparison registry entry when a comparison goes away' {
        $observedKeys = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($entry in $script:ComparisonObserved) {
            $p = $entry -split '\|'
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            if (-not $observedKeys.ContainsKey($k)) { $observedKeys[$k] = 0 }
            $observedKeys[$k]++
        }
        $stale = foreach ($line in $script:ComparisonRegistry) {
            $p = $line -split '\|'
            $k = $p[0] + '|' + $p[1] + '|' + $p[2]
            $have = if ($observedKeys.ContainsKey($k)) { $observedKeys[$k] } else { 0 }
            if ($have -lt 1) { $line }
        }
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
