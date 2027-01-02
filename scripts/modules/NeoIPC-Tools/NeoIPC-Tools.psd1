# Module manifest for module 'NeoIPC-Tools'
#
# Author: Brar Piening
#
@{
    # Script module file associated with this manifest.
    RootModule = 'NeoIPC-Tools.psm1'

    # Version number of this module.
    ModuleVersion = '0.1.0.0'

    # ID used to uniquely identify this module
    GUID = 'd8df5879-3dff-4c3d-ba9e-cbc1205340c1'

    # Author of this module
    Author = 'Brar Piening'

    # Company or vendor of this module
    CompanyName = 'NeoIPC Project'

    # Copyright statement for this module
    Copyright = '(c) 2025, NeoIPC Project.'

    # Description of the functionality provided by this module
    Description = 'PowerShell tools for NeoIPC Surveillance: DHIS2 admin, report generation helpers, and pipeline-composable data inspection.'

    # Minimum version of the PowerShell engine required by this module
    PowerShellVersion = '7.6'

    # Functions to export from this module, for best performance, do not use wildcards and do not delete the entry, use an empty array if there are no functions to export.
    FunctionsToExport = @(
        # Auth
        'Resolve-NeoIPCAuth'
        'Get-NeoIPCAuthPassword'
        'Test-DHIS2PersonalAccessToken'
        # OrgUnits
        'Get-NeoIPCDepartments'
        'Get-NeoIPCServerKey'
        'Read-OrgUnitInfo'
        # Onboarding
        'New-NeoIPCHospitalCode'
        'Resolve-NeoIPCHospitalCode'
        'Add-NeoIPCPartnerSite'
        'Get-NeoIPCMapCoordinates'
        'Add-NeoIPCMetadataCountry'
        # DataElements
        'Get-NeoIPCDataElementCodes'
        # QuartoHelpers
        'Get-NeoIPCRenderLogLevel',
        'Test-NeoIPCRenderAnnouncement'
        'Test-NeoIPCRenderWarningHead'
        'Resolve-NeoIPCReportHostname'
        'Invoke-WithNeoIPCAuth'
        'Invoke-QuartoRender'
        'Invoke-Rscript'
        'Build-QmdParamPairs'
        'Format-QmdParamValue'
        'Write-NeoIPCBuildReport'
        'New-NeoIPCBuildStep'
        'Complete-NeoIPCBuildStep'
        'Get-NeoIPCParameterSnapshot'
        'Test-QuartoInstallation'
        'Split-NeoIPCLocale'
        'Resolve-NeoIPCLocaleQmd'
        'Resolve-NeoIPCReportFolder'
        'Initialize-NeoIPCReportFolder'
        'Use-ScopedEnvironment'
        # ReportEdition
        'Get-NeoIPCReportPreset'
        'Get-NeoIPCComparedReferenceName'
        'Get-NeoIPCReferenceDatasetDepartmentCount'
        'Get-NeoIPCReferenceDatasetEdition'
        'Get-NeoIPCReferenceEditionPresetConflict'
        'Resolve-NeoIPCReferenceEditionDoi'
        'Test-NeoIPCPathWithin'
        'Test-NeoIPCFolderWithin'
        'Assert-NeoIPCFolderWritable'
        # ConfidenceIntervals
        'Assert-NeoIPCConfidenceIntervalsValue'
        # PAT
        'Read-DHIS2PersonalAccessToken'
        'Remove-DHIS2PersonalAccessToken'
        'Clear-DHIS2PersonalAccessTokens'
        # UserInfo
        'Read-UserInfo'
        # UserRoleMigration
        'Update-NeoIPCUserRoleAssignment'
        # RecordedOptionCodes
        'Find-NeoIPCUnresolvedOptionValue'
        'Update-NeoIPCRecordedOptionCode'
        'Remove-NeoIPCUnlistedOption'
        # Tracker
        'Read-PatientInfo'
        'Read-EnrolmentInfo'
        'Read-EventInfo'
        'Remove-NeoIPCPatient'
        # InfectiousAgents
        'Find-NextFreeInfectiousAgentId'
        'Add-NeoIPCInfectiousAgentUid'
        'Get-NeoIPCInfectiousAgentCodeSet'
        'Export-NeoIPCInfectiousAgentCodeSet'
        # The Core Protocol's list of infectious agents and its reporting groups
        'Build-NeoIPCInfectiousAgentList'
        'Build-NeoIPCReportingGroupDefinition'
        # The Core Protocol's release languages
        'Read-NeoIPCProtocolReleaseLanguage'
        'Get-NeoIPCProtocolTranslationDigest'
        'Resolve-NeoIPCProtocolReleaseLanguage'
        # Metadata pipeline
        'ConvertFrom-NeoIPCMetadataJson'
        'ConvertTo-NeoIPCMetadataJson'
        'Compare-NeoIPCMetadata'
        'Test-NeoIPCMetadataRoundTrip'
        'Merge-NeoIPCMetadataJson'
        'Select-NeoIPCMetadataClosure'
        'Test-NeoIPCMetadataExpression'
        'Update-NeoIPCMetadata'
        'New-NeoIPCMetadataPackage'
        'Import-NeoIPCMetadata'
        'Deploy-NeoIPCMetadata'
        'Test-NeoIPCMetadataImport'
        'Test-NeoIPCProgramRuleActionServed'
        'Export-NeoIPCMetadataTranslation'
        'Import-NeoIPCMetadataTranslation'
        'Update-NeoIPCMetadataDirectory'
        # Play demo-data pipeline (committed synthetic tracker data)
        'New-NeoIPCPlayDataPackage'
        'Import-NeoIPCPlayData'
        'Export-NeoIPCPlayDataCsv'
        # Metadata generation (ontology / matrix-driven)
        'New-NeoIPCPathogenOptionSet'
        'New-NeoIPCPathogenDataElement'
        'New-NeoIPCPathogenVariable'
        'New-NeoIPCPathogenRule'
        'New-NeoIPCPathogenFieldGatingVariable'
        'New-NeoIPCPathogenFieldGatingRule'
        'New-NeoIPCPathogenVirusVariable'
        'New-NeoIPCPathogenVirusRule'
        'New-NeoIPCSubstanceDataElement'
        'New-NeoIPCSubstanceVariable'
        'New-NeoIPCSubstanceRule'
        'Compare-NeoIPCGeneratedMetadata'
        'Update-NeoIPCGeneratedMetadataDirectory'
        # Antibiotic-domain generation (option set + ATC/AWaRe groups + group-sets)
        'New-NeoIPCAntimicrobialOptionSet'
        'New-NeoIPCAntibioticOptionGroup'
        'New-NeoIPCAntibioticOptionGroupSet'
        # Antibiotic translation catalogue (po/antibiotics.pot + .po)
        'Export-NeoIPCAntibioticTranslation'
        # The lists' names in the reports' languages
        'Export-NeoIPCReportListName'
        # Data dictionary
        'Export-NeoIPCDataDictionary'
        # Report call surface
        'Get-ReportNeoipcrCallSurface'
    )

    # Cmdlets to export from this module
    CmdletsToExport = @()

    # Variables to export from this module
    VariablesToExport = @()

    # Aliases to export from this module
    AliasesToExport = @(
        'Read-PAT'
        'Remove-PAT'
        'Clear-PATs'
    )

    # Format files that set how the module's own objects render, applied when the module is imported.
    FormatsToProcess = @('NeoIPC-Tools.format.ps1xml')

    # Private data to pass to the module specified in RootModule/ModuleToProcess.
    PrivateData = @{

        PSData = @{
            Tags = 'NeoIPC', 'Surveillance', 'DHIS2'
            LicenseUri = 'https://opensource.org/license/mit'
            ProjectUri = 'https://neoipc.org'
            IconUri = 'https://neoipc.org/wp-content/uploads/2021/06/LOGO-NEOIPC-SQUARE-COLOR.png'
            Prerelease = 'Alpha1'
            RequireLicenseAcceptance = $false
        }
    }
}
