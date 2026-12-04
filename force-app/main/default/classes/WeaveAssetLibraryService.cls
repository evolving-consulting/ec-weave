/**
 * Reusable, cross-template library of images/icons/logos (Weave_Asset__c), generalized off of
 * WeaveBrandService's file-handling methods (which are keyed to a single Weave_Brand__c).
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.ApexDoc')
public with sharing class WeaveAssetLibraryService {

    public static List<WeaveBuilderDTOs.WeaveAssetDTO> getAssets(String assetType) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        List<Weave_Asset__c> rows = String.isNotBlank(assetType)
            ? [SELECT Id, Name, Description__c, Status__c, Asset_Type__c,
                      Content_Document_Id__c, Public_URL__c, Tags__c, LastModifiedDate
               FROM Weave_Asset__c WHERE Status__c = 'Active' AND Asset_Type__c = :assetType
               WITH USER_MODE ORDER BY Name ASC LIMIT 2000]
            : [SELECT Id, Name, Description__c, Status__c, Asset_Type__c,
                      Content_Document_Id__c, Public_URL__c, Tags__c, LastModifiedDate
               FROM Weave_Asset__c WHERE Status__c = 'Active'
               WITH USER_MODE ORDER BY Name ASC LIMIT 2000];
        List<WeaveBuilderDTOs.WeaveAssetDTO> results = new List<WeaveBuilderDTOs.WeaveAssetDTO>();
        for (Weave_Asset__c a : rows) {
            results.add(toDto(a));
        }
        return results;
    }

    public static WeaveBuilderDTOs.WeaveAssetDTO saveAsset(WeaveBuilderDTOs.WeaveAssetDTO dto) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (dto == null) throw new AuraHandledException('Asset data is required.');
        if (String.isBlank(dto.name)) throw new AuraHandledException('Asset name is required.');

        Weave_Asset__c asset = new Weave_Asset__c(
            Id = dto.id,
            Name = dto.name,
            Description__c = dto.description,
            Status__c = String.isBlank(dto.status) ? 'Active' : dto.status,
            Asset_Type__c = String.isBlank(dto.assetType) ? 'Image' : dto.assetType,
            Content_Document_Id__c = dto.contentDocumentId,
            Public_URL__c = dto.publicUrl,
            Tags__c = dto.tags
        );
        upsert as user asset;

        List<Weave_Asset__c> reloaded = [
            SELECT Id, Name, Description__c, Status__c, Asset_Type__c,
                   Content_Document_Id__c, Public_URL__c, Tags__c, LastModifiedDate
            FROM Weave_Asset__c WHERE Id = :asset.Id WITH USER_MODE LIMIT 1
        ];
        return reloaded.isEmpty() ? toDto(asset) : toDto(reloaded[0]);
    }

    public static void deleteAsset(Id assetId) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (assetId == null) return;
        List<Weave_Asset__c> records = [
            SELECT Id FROM Weave_Asset__c WHERE Id = :assetId WITH USER_MODE LIMIT 1
        ];
        if (!records.isEmpty()) {
            delete as user records;
        }
    }

    /**
     * Creates (or reuses) a public ContentDistribution link for contentVersionId and, when
     * assetId is given, stamps the asset's Content_Document_Id__c / Public_URL__c — the same
     * two-step upload-then-link flow WeaveBrandService.createBrandPublicImageLink uses for a
     * brand's logo.
     */
    public static String createAssetPublicLink(Id assetId, Id contentVersionId) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        List<ContentDistribution> existing = [
            SELECT ContentDownloadUrl FROM ContentDistribution
            WHERE ContentVersionId = :contentVersionId
            WITH USER_MODE LIMIT 1
        ];
        String publicUrl;
        if (!existing.isEmpty() && String.isNotBlank(existing[0].ContentDownloadUrl)) {
            publicUrl = existing[0].ContentDownloadUrl;
        } else {
            ContentDistribution cd = new ContentDistribution();
            cd.Name = 'Weave Asset';
            cd.ContentVersionId = contentVersionId;
            cd.PreferencesAllowViewInBrowser = true;
            cd.PreferencesLinkLatestVersion = true;
            cd.PreferencesNotifyOnVisit = false;
            cd.PreferencesPasswordRequired = false;
            insert as user cd;
            cd = [SELECT ContentDownloadUrl FROM ContentDistribution WHERE Id = :cd.Id WITH USER_MODE LIMIT 1];
            publicUrl = cd.ContentDownloadUrl;
        }

        if (assetId != null && String.isNotBlank(publicUrl)) {
            List<ContentVersion> versions = [
                SELECT ContentDocumentId FROM ContentVersion
                WHERE Id = :contentVersionId WITH USER_MODE LIMIT 1
            ];
            if (!versions.isEmpty()) {
                update as user new Weave_Asset__c(
                    Id = assetId,
                    Content_Document_Id__c = versions[0].ContentDocumentId,
                    Public_URL__c = publicUrl
                );
            }
        }
        return publicUrl;
    }

    private static WeaveBuilderDTOs.WeaveAssetDTO toDto(Weave_Asset__c a) {
        WeaveBuilderDTOs.WeaveAssetDTO dto = new WeaveBuilderDTOs.WeaveAssetDTO();
        dto.id = a.Id;
        dto.name = a.Name;
        dto.description = a.Description__c;
        dto.status = a.Status__c;
        dto.assetType = a.Asset_Type__c;
        dto.contentDocumentId = a.Content_Document_Id__c;
        dto.publicUrl = a.Public_URL__c;
        dto.tags = a.Tags__c;
        dto.lastModifiedDate = a.LastModifiedDate;
        return dto;
    }
}
