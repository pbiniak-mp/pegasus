public with sharing class DesignRevisionService {
	private static final String CLASS_NAME = 'DesignRevisionService';
	private static final String ERR_DEACTIVATE_REVISIONS = 'Failed to deactivate other Design Revisions';
	private static final String ERR_DELETE_CONTENT_LINKS = 'Failed to delete ContentDocumentLinks from Opportunity';
	private static final String ERR_INSERT_CONTENT_LINKS = 'Failed to insert ContentDocumentLinks to Opportunity';
	private static final String ERR_UPDATE_OPPORTUNITIES = 'Failed to update Opportunities after Design Revision activation';
	private static final String ERR_CREATE_NEW_REVISION = 'Unhandled error during createNewRevision';
	private static final String ERR_SYNC_OPP_STAGE = 'Failed to sync Opportunity StageName from Design Revision status';

	private static final String OPPORTUNITY_STAGE_DESIGN = 'Design';
	// Not copied from the Opportunity: it keeps the number in Active_Revision_Number__c.
	private static final String FIELD_REVISION_NUMBER = 'Revision_Number__c';

	private static final Map<String, String> DR_STATUS_TO_OPP_STAGE = new Map<String, String>{
		Constants.DESIGN_REVISION_STATUS_QUOTE => Constants.OPPORTUNITY_STAGE_QUOTE,
		Constants.DESIGN_REVISION_STATUS_CLOSED => Constants.OPPORTUNITY_STAGE_OFFERED
	};

	// Technical fields mirrored from the active Design Revision onto its Opportunity.
	// Keep this set in sync with the assignments in buildOpportunity().
	private static final Set<String> SYNCED_FIELDS = new Set<String>{
		'Array_Azimuth__c',
		'Ballast_Block_Specification__c',
		'Building_Height_ft__c',
		'Code_Standard__c',
		'DesignPreference__c',
		'Existing_or_new_construction__c',
		'Exposure_Category__c',
		'Ground_Slope__c',
		'Landfill_Location__c',
		'Maximum_System_Weight_Limit_lbs__c',
		'Module_Length_mm__c',
		'Module_Manufacturer__c',
		'Module_Model_Number__c',
		'Module_Thickness_mm__c',
		'Module_Wattage__c',
		'Module_Wattage_W__c',
		'Module_Weight_lbs__c',
		'Module_Width_mm__c',
		'Panel_Orientation__c',
		'Panel_Tilt__c',
		'Parapet_Height_in__c',
		'Parapet_Width_in__c',
		'Planned_Install_Date__c',
		'Point_Load_Limit_psf__c',
		'Priority__c',
		'Product_Line__c',
		'ProjectName__c',
		'Project_Wattage_kW__c',
		'Revision_Number__c',
		'Risk_Category__c',
		'Roof_Pitch__c',
		'Roof_Surface__c',
		'Setback_Distance_ft__c',
		'Structural_Load_Limit_psf__c',
		'System_Configuration__c',
		'System_Type__c',
		'Total_Attachments__c',
		'UL_3741_compliance__c',
		'Wind_Speed_mph__c'
	};

	// The first revision of an Opportunity in the Design stage (normally the one created
	// by the Create_Design_Revision_On_Design_Stage flow, e.g. on Lead conversion) is
	// active right away. Later revisions are still activated by hand ("Set as Active").
	// Blank synced fields are filled from the Opportunity first, so that the activation
	// cannot erase values the revision was not created with.
	public static void activateFirstRevision(List<Design_Revision__c> revisions) {
		Set<Id> oppIds = new Set<Id>();
		for (Design_Revision__c rev : revisions) {
			oppIds.add(rev.Opportunity__c);
		}
		for (Design_Revision__c existing : DesignRevisionSelector.getRevisionsByOpportunityIds(oppIds)) {
			oppIds.remove(existing.Opportunity__c);
		}
		for (Design_Revision__c rev : revisions) {
			if (rev.Is_Active__c == true) {
				oppIds.remove(rev.Opportunity__c);
			}
		}
		if (oppIds.isEmpty()) return;

		Map<Id, Opportunity> oppsAwaitingRevision = new Map<Id, Opportunity>(
			OpportunitySelector.getSyncedFieldsByIdsAndStage(oppIds, OPPORTUNITY_STAGE_DESIGN)
		);

		for (Design_Revision__c rev : revisions) {
			// remove() makes sure only one revision per Opportunity is activated
			Opportunity opp = oppsAwaitingRevision.remove(rev.Opportunity__c);
			if (opp == null) continue;

			for (String field : SYNCED_FIELDS) {
				if (field != FIELD_REVISION_NUMBER && rev.get(field) == null) {
					rev.put(field, opp.get(field));
				}
			}
			rev.Is_Active__c = true;
		}
	}

	public static List<Design_Revision__c> filterActivated(
		List<Design_Revision__c> newList,
		Map<Id, Design_Revision__c> oldMap
	) {
		List<Design_Revision__c> result = new List<Design_Revision__c>();
		for (Design_Revision__c dr : newList) {
			Boolean wasActive = oldMap != null && oldMap.get(dr.Id).Is_Active__c == true;
			if (dr.Is_Active__c == true && !wasActive) {
				result.add(dr);
			}
		}
		return result;
	}

	public static void handleActivation(List<Design_Revision__c> activatedRevisions) {
		Map<Id, Design_Revision__c> oppIdToActiveRevision = buildOppToRevisionMap(activatedRevisions);
		Set<Id> oppIds = oppIdToActiveRevision.keySet();

		Set<Id> activeRevisionIds = new Set<Id>();
		for (Design_Revision__c dr : oppIdToActiveRevision.values()) {
			activeRevisionIds.add(dr.Id);
		}

		List<Design_Revision__c> allRevisions = DesignRevisionSelector.getRevisionsByOpportunityIds(oppIds);
		Set<Id> allRevisionIds = new Set<Id>();
		for (Design_Revision__c dr : allRevisions) {
			allRevisionIds.add(dr.Id);
		}

		deactivateOtherRevisions(allRevisions, activeRevisionIds);
		relinkFiles(oppIds, oppIdToActiveRevision, activeRevisionIds, allRevisionIds);
		updateOpportunities(oppIdToActiveRevision);

		// (f) Recalculate Quote amounts on the Opportunity. Runs last so that
		// Opportunity.Design_Revision__c already points at the newly active revision
		// before OpportunityAmountService queries it.
		try {
			OpportunityAmountService.recalculate(new Set<Id>(oppIds));
		} catch (Exception e) {
			throw e;
		}
	}

	// Mirrors technical field edits made on an ALREADY-active revision onto its
	// Opportunity. Activation itself (false -> true) is fully handled by
	// handleActivation; this covers the case where synced fields are populated or
	// changed on a revision that was already active, e.g. module dimensions filled
	// in after the revision was set active.
	public static void syncActiveRevisionFieldChanges(
		List<Design_Revision__c> revisions,
		Map<Id, Design_Revision__c> oldMap
	) {
		if (oldMap == null) return;
		Map<Id, Design_Revision__c> oppIdToRevision = new Map<Id, Design_Revision__c>();
		for (Design_Revision__c rev : revisions) {
			Design_Revision__c oldRev = oldMap.get(rev.Id);
			Boolean stayedActive = rev.Is_Active__c == true && oldRev.Is_Active__c == true;
			if (!stayedActive || rev.Opportunity__c == null) continue;
			for (String f : SYNCED_FIELDS) {
				if (rev.get(f) != oldRev.get(f)) {
					oppIdToRevision.put(rev.Opportunity__c, rev);
					break;
				}
			}
		}
		if (oppIdToRevision.isEmpty()) return;

		updateOpportunities(oppIdToRevision);
		OpportunityAmountService.recalculate(new Set<Id>(oppIdToRevision.keySet()));
	}

	private static Map<Id, Design_Revision__c> buildOppToRevisionMap(List<Design_Revision__c> revisions) {
		Map<Id, Design_Revision__c> result = new Map<Id, Design_Revision__c>();
		for (Design_Revision__c dr : revisions) {
			result.put(dr.Opportunity__c, dr);
		}
		return result;
	}

	private static void deactivateOtherRevisions(
		List<Design_Revision__c> allRevisions,
		Set<Id> activeRevisionIds
	) {
		List<Design_Revision__c> toDeactivate = new List<Design_Revision__c>();
		for (Design_Revision__c dr : allRevisions) {
			if (!activeRevisionIds.contains(dr.Id) && dr.Is_Active__c) {
				toDeactivate.add(new Design_Revision__c(Id = dr.Id, Is_Active__c = false));
			}
		}
		if (!toDeactivate.isEmpty()) {
			TriggerHandler.bypass(Constants.DESIGN_REVISION_HANDLER_NAME);
			try {
				update toDeactivate;
			} catch (Exception e) {
				BoltErrorLogger.logError(
					CLASS_NAME,
					'deactivateOtherRevisions',
					ERR_DEACTIVATE_REVISIONS + ': ' + e.getMessage(),
					e.getStackTraceString(),
					Constants.SOURCE_TYPE_APEX,
					Constants.SEVERITY_ERROR,
					UserInfo.getUserId(),
					null
				);
				throw e;
			} finally {
				TriggerHandler.clearBypass(Constants.DESIGN_REVISION_HANDLER_NAME);
			}
		}
	}

	private static void relinkFiles(
		Set<Id> oppIds,
		Map<Id, Design_Revision__c> oppIdToActiveRevision,
		Set<Id> activeRevisionIds,
		Set<Id> allRevisionIds
	) {
		List<ContentDocumentLink> revisionCDLs = ContentDocumentLinkSelector.getByLinkedEntityIds(allRevisionIds);

		Set<Id> revisionDocIds = new Set<Id>();
		for (ContentDocumentLink cdl : revisionCDLs) {
			revisionDocIds.add(cdl.ContentDocumentId);
		}

		Map<Id, Id> activeRevIdToOppId = new Map<Id, Id>();
		for (Id oppId : oppIdToActiveRevision.keySet()) {
			activeRevIdToOppId.put(oppIdToActiveRevision.get(oppId).Id, oppId);
		}

		// Documents the new active revision wants on each Opportunity.
		Map<Id, Set<Id>> activeDocIdsByOpp = new Map<Id, Set<Id>>();
		for (ContentDocumentLink cdl : revisionCDLs) {
			if (activeRevisionIds.contains(cdl.LinkedEntityId)) {
				Id oppId = activeRevIdToOppId.get(cdl.LinkedEntityId);
				if (!activeDocIdsByOpp.containsKey(oppId)) {
					activeDocIdsByOpp.put(oppId, new Set<Id>());
				}
				activeDocIdsByOpp.get(oppId).add(cdl.ContentDocumentId);
			}
		}

		// Delta only: drop Opportunity links of revision files that no longer belong
		// to the active revision, keep (do not delete and recreate) the ones that do.
		List<ContentDocumentLink> oppCDLs = ContentDocumentLinkSelector.getByLinkedEntityIds(oppIds);
		List<ContentDocumentLink> toDelete = new List<ContentDocumentLink>();
		Set<String> alreadyLinked = new Set<String>();
		for (ContentDocumentLink cdl : oppCDLs) {
			if (!revisionDocIds.contains(cdl.ContentDocumentId)) {
				continue;
			}
			Set<Id> keepDocIds = activeDocIdsByOpp.get(cdl.LinkedEntityId);
			if (keepDocIds != null && keepDocIds.contains(cdl.ContentDocumentId)) {
				alreadyLinked.add(cdl.LinkedEntityId + '|' + cdl.ContentDocumentId);
			} else {
				toDelete.add(cdl);
			}
		}
		if (!toDelete.isEmpty()) {
			try {
				new FileLinkWriter().deleteLinks(toDelete);
			} catch (Exception e) {
				BoltErrorLogger.logError(
					CLASS_NAME,
					'relinkFiles',
					ERR_DELETE_CONTENT_LINKS + ': ' + e.getMessage(),
					e.getStackTraceString(),
					Constants.SOURCE_TYPE_APEX,
					Constants.SEVERITY_ERROR,
					UserInfo.getUserId(),
					null
				);
				throw e;
			}
		}

		List<ContentDocumentLink> toInsert = new List<ContentDocumentLink>();
		for (ContentDocumentLink cdl : revisionCDLs) {
			if (!activeRevisionIds.contains(cdl.LinkedEntityId)) {
				continue;
			}
			Id oppId = activeRevIdToOppId.get(cdl.LinkedEntityId);
			if (alreadyLinked.contains(oppId + '|' + cdl.ContentDocumentId)) {
				continue;
			}
			toInsert.add(
				new ContentDocumentLink(
					ContentDocumentId = cdl.ContentDocumentId,
					LinkedEntityId = oppId,
					ShareType = cdl.ShareType,
					Visibility = cdl.Visibility
				)
			);
		}
		if (!toInsert.isEmpty()) {
			try {
				new FileLinkWriter().insertLinks(toInsert);
			} catch (Exception e) {
				BoltErrorLogger.logError(
					CLASS_NAME,
					'relinkFiles',
					ERR_INSERT_CONTENT_LINKS + ': ' + e.getMessage(),
					e.getStackTraceString(),
					Constants.SOURCE_TYPE_APEX,
					Constants.SEVERITY_ERROR,
					UserInfo.getUserId(),
					null
				);
				throw e;
			}
		}
	}

	// Removing a ContentDocumentLink requires owning the file, being its collaborator or
	// Modify All Data. Designers activate revisions whose files were uploaded by someone
	// else, so the plain user-mode delete failed with INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY.
	// Mirroring files between a revision and its Opportunity is a system housekeeping step,
	// not a user action, so it runs in system mode. Only this class touches these links.
	private without sharing class FileLinkWriter {
		public void deleteLinks(List<ContentDocumentLink> links) {
			delete links;
		}

		public void insertLinks(List<ContentDocumentLink> links) {
			insert links;
		}
	}

	private static void updateOpportunities(Map<Id, Design_Revision__c> oppIdToActiveRevision) {
		List<Opportunity> toUpdate = new List<Opportunity>();
		for (Id oppId : oppIdToActiveRevision.keySet()) {
			toUpdate.add(buildOpportunity(oppId, oppIdToActiveRevision.get(oppId)));
		}
		if (!toUpdate.isEmpty()) {
			try {
				update toUpdate;
			} catch (Exception e) {
				BoltErrorLogger.logError(
					CLASS_NAME,
					'updateOpportunities',
					ERR_UPDATE_OPPORTUNITIES + ': ' + e.getMessage(),
					e.getStackTraceString(),
					Constants.SOURCE_TYPE_APEX,
					Constants.SEVERITY_ERROR,
					UserInfo.getUserId(),
					null
				);
				throw e;
			}
		}
	}

	private static Opportunity buildOpportunity(Id oppId, Design_Revision__c dr) {
		return new Opportunity(
			Id = oppId,
			Design_Revision__c = dr.Id,
			Array_Azimuth__c = dr.Array_Azimuth__c,
			Ballast_Block_Specification__c = dr.Ballast_Block_Specification__c,
			Building_Height_ft__c = dr.Building_Height_ft__c,
			Code_Standard__c = dr.Code_Standard__c,
			DesignPreference__c = dr.DesignPreference__c,
			Existing_or_new_construction__c = dr.Existing_or_new_construction__c,
			Exposure_Category__c = dr.Exposure_Category__c,
			Ground_Slope__c = dr.Ground_Slope__c,
			Landfill_Location__c = dr.Landfill_Location__c,
			Maximum_System_Weight_Limit_lbs__c = dr.Maximum_System_Weight_Limit_lbs__c,
			Module_Length_mm__c = dr.Module_Length_mm__c,
			Module_Manufacturer__c = dr.Module_Manufacturer__c,
			Module_Model_Number__c = dr.Module_Model_Number__c,
			Module_Thickness_mm__c = dr.Module_Thickness_mm__c,
			Module_Wattage__c = dr.Module_Wattage__c,
			Module_Wattage_W__c = dr.Module_Wattage_W__c,
			Module_Weight_lbs__c = dr.Module_Weight_lbs__c,
			Module_Width_mm__c = dr.Module_Width_mm__c,
			Panel_Orientation__c = dr.Panel_Orientation__c,
			Panel_Tilt__c = dr.Panel_Tilt__c,
			Parapet_Height_in__c = dr.Parapet_Height_in__c,
			Parapet_Width_in__c = dr.Parapet_Width_in__c,
			Planned_Install_Date__c = dr.Planned_Install_Date__c,
			Point_Load_Limit_psf__c = dr.Point_Load_Limit_psf__c,
			Priority__c = dr.Priority__c,
			Product_Line__c = dr.Product_Line__c,
			ProjectName__c = dr.ProjectName__c,
			Project_Wattage_kW__c = dr.Project_Wattage_kW__c,
			// RR segment of Project_Code__c; ProjectCodeService reads it in the
			// Opportunity before-update trigger this DML fires.
			Active_Revision_Number__c = dr.Revision_Number__c,
			Risk_Category__c = dr.Risk_Category__c,
			Roof_Pitch__c = dr.Roof_Pitch__c,
			Roof_Surface__c = dr.Roof_Surface__c,
			Setback_Distance_ft__c = dr.Setback_Distance_ft__c,
			Structural_Load_Limit_psf__c = dr.Structural_Load_Limit_psf__c,
			System_Configuration__c = dr.System_Configuration__c,
			System_Type__c = dr.System_Type__c,
			Total_Attachments__c = dr.Total_Attachments__c,
			UL_3741_compliance__c = dr.UL_3741_compliance__c,
			Wind_Speed_mph__c = dr.Wind_Speed_mph__c
		);
	}

	public static void syncOpportunityStageOnStatusChange(
		List<Design_Revision__c> revisions,
		Map<Id, Design_Revision__c> oldMap
	) {
		if (oldMap == null) return;
		Map<Id, String> oppIdToTargetStage = new Map<Id, String>();
		for (Design_Revision__c rev : revisions) {
			Design_Revision__c oldRev = oldMap.get(rev.Id);
			if (rev.Status__c == oldRev.Status__c || rev.Opportunity__c == null) continue;
			String targetStage = DR_STATUS_TO_OPP_STAGE.get(rev.Status__c);
			if (targetStage == null) continue;
			oppIdToTargetStage.put(rev.Opportunity__c, targetStage);
		}
		if (oppIdToTargetStage.isEmpty()) return;

		List<Opportunity> opps = OpportunitySelector.getOpportunitiesByIds(oppIdToTargetStage.keySet());
		List<Opportunity> toUpdate = new List<Opportunity>();
		for (Opportunity opp : opps) {
			String target = oppIdToTargetStage.get(opp.Id);
			if (opp.StageName != target) {
				toUpdate.add(new Opportunity(Id = opp.Id, StageName = target));
			}
		}
		if (toUpdate.isEmpty()) return;

		try {
			update toUpdate;
		} catch (Exception e) {
			BoltErrorLogger.logError(
				CLASS_NAME,
				'syncOpportunityStageOnStatusChange',
				ERR_SYNC_OPP_STAGE + ': ' + e.getMessage(),
				e.getStackTraceString(),
				Constants.SOURCE_TYPE_APEX,
				Constants.SEVERITY_ERROR,
				UserInfo.getUserId(),
				null
			);
			throw e;
		}
	}

	// Stamps the date a revision entered Closed so list views can show a rolling window
	// of recently closed revisions. Cleared again when the revision is reopened.
	public static void stampClosedDate(
		List<Design_Revision__c> revisions,
		Map<Id, Design_Revision__c> oldMap
	) {
		for (Design_Revision__c rev : revisions) {
			Boolean isInsert = oldMap == null;
			Boolean wasClosed = !isInsert
				&& oldMap.get(rev.Id).Status__c == Constants.DESIGN_REVISION_STATUS_CLOSED;
			Boolean isClosed = rev.Status__c == Constants.DESIGN_REVISION_STATUS_CLOSED;

			if (isClosed && !wasClosed) {
				rev.Closed_Date__c = Date.today();
			} else if (!isClosed && wasClosed) {
				rev.Closed_Date__c = null;
			}
		}
	}

	public static void assignOwnerOnStatusChange(
		List<Design_Revision__c> revisions,
		Map<Id, Design_Revision__c> oldMap
	) {
		if (oldMap == null) return;
		Id currentUserId = UserInfo.getUserId();
		for (Design_Revision__c rev : revisions) {
			Design_Revision__c oldRev = oldMap.get(rev.Id);
			Boolean changedToAssigned = rev.Status__c == Constants.DESIGN_REVISION_STATUS_ASSIGNED
				&& oldRev.Status__c != Constants.DESIGN_REVISION_STATUS_ASSIGNED;
			if (changedToAssigned) {
				rev.Assign_To__c = currentUserId;
			}
		}
	}

	public static void buildNames(List<Design_Revision__c> revisions, Map<Id, Design_Revision__c> oldMap) {
		Set<Id> oppIds = new Set<Id>();
		for (Design_Revision__c rev : revisions) {
			Boolean isInsert = oldMap == null;
			Boolean revNumChanged = !isInsert && oldMap.get(rev.Id).Revision_Number__c != rev.Revision_Number__c;
			if (isInsert || revNumChanged) {
				oppIds.add(rev.Opportunity__c);
			}
		}

		if (oppIds.isEmpty()) return;

		Map<Id, Opportunity> oppMap = new Map<Id, Opportunity>(
			OpportunitySelector.getOpportunitiesByIds(oppIds)
		);

		for (Design_Revision__c rev : revisions) {
			Boolean isInsert = oldMap == null;
			Boolean revNumChanged = !isInsert && oldMap.get(rev.Id).Revision_Number__c != rev.Revision_Number__c;
			if (isInsert || revNumChanged) {
				Opportunity opp = oppMap.get(rev.Opportunity__c);
				String opportunityName = (opp != null && String.isNotBlank(opp.Name)) ? opp.Name : Constants.DESIGN_REVISION_UNKNOWN_ACCOUNT;
				String revNum = String.isNotBlank(rev.Revision_Number__c) ? rev.Revision_Number__c : Constants.DESIGN_REVISION_NAME_DEFAULT_NUMBER;
				rev.Name = opportunityName + ' (' + Constants.DESIGN_REVISION_NAME_PREFIX + revNum + ')';
			}
		}
	}

	public static Id createNewRevision(Id currentRevisionId, String revisionReason, String projectNotes) {
		try {
			Design_Revision__c current = DesignRevisionSelector.getDesignRevisionById(currentRevisionId);

			Integer count = [
				SELECT COUNT()
				FROM Design_Revision__c
				WHERE Opportunity__c = :current.Opportunity__c
			];
			String nextNumber = count < 10 ? '0' + String.valueOf(count) : String.valueOf(count);

			Design_Revision__c newRev = new Design_Revision__c(
				Opportunity__c = current.Opportunity__c,
				Parent_Revision__c = currentRevisionId,
				Revision_Number__c = nextNumber,
				Revision_Reason__c = revisionReason,
				Project_Notes__c = projectNotes,
				Is_Active__c = false,
				Status__c = Constants.DESIGN_REVISION_STATUS_NEW,
				Assign_To__c = current.Assign_To__c,
				Array_Azimuth__c = current.Array_Azimuth__c,
				Ballast_Block_Specification__c = current.Ballast_Block_Specification__c,
				Building_Height_ft__c = current.Building_Height_ft__c,
				Code_Standard__c = current.Code_Standard__c,
				DesignPreference__c = current.DesignPreference__c,
				Distributor__c = current.Distributor__c,
				Existing_or_new_construction__c = current.Existing_or_new_construction__c,
				Exposure_Category__c = current.Exposure_Category__c,
				Ground_Slope__c = current.Ground_Slope__c,
				Landfill_Location__c = current.Landfill_Location__c,
				Maximum_System_Weight_Limit_lbs__c = current.Maximum_System_Weight_Limit_lbs__c,
				Module_Length_mm__c = current.Module_Length_mm__c,
				Module_Manufacturer__c = current.Module_Manufacturer__c,
				Module_Model_Number__c = current.Module_Model_Number__c,
				Module_Thickness_mm__c = current.Module_Thickness_mm__c,
				Module_Wattage__c = current.Module_Wattage__c,
				Module_Wattage_W__c = current.Module_Wattage_W__c,
				Module_Weight_lbs__c = current.Module_Weight_lbs__c,
				Module_Width_mm__c = current.Module_Width_mm__c,
				Panel_Orientation__c = current.Panel_Orientation__c,
				Panel_Tilt__c = current.Panel_Tilt__c,
				Parapet_Height_in__c = current.Parapet_Height_in__c,
				Parapet_Width_in__c = current.Parapet_Width_in__c,
				Planned_Install_Date__c = current.Planned_Install_Date__c,
				Point_Load_Limit_psf__c = current.Point_Load_Limit_psf__c,
				Priority__c = current.Priority__c,
				Product_Line__c = current.Product_Line__c,
				ProjectName__c = current.ProjectName__c,
				Project_Wattage_kW__c = current.Project_Wattage_kW__c,
				Risk_Category__c = current.Risk_Category__c,
				Roof_Pitch__c = current.Roof_Pitch__c,
				Roof_Surface__c = current.Roof_Surface__c,
				Setback_Distance_ft__c = current.Setback_Distance_ft__c,
				Structural_Load_Limit_psf__c = current.Structural_Load_Limit_psf__c,
				System_Configuration__c = current.System_Configuration__c,
				System_Type__c = current.System_Type__c,
				Total_Attachments__c = current.Total_Attachments__c,
				UL_3741_compliance__c = current.UL_3741_compliance__c,
				Wind_Speed_mph__c = current.Wind_Speed_mph__c
			);

			insert newRev;
			return newRev.Id;

		} catch (Exception e) {
			BoltErrorLogger.logError(
				CLASS_NAME,
				'createNewRevision',
				ERR_CREATE_NEW_REVISION + ': ' + e.getMessage(),
				e.getStackTraceString(),
				Constants.SOURCE_TYPE_APEX,
				Constants.SEVERITY_ERROR,
				UserInfo.getUserId(),
				currentRevisionId
			);
			throw e;
		}
	}
}
