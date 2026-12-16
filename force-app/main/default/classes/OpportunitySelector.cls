public inherited sharing class OpportunitySelector {

	public static List<Opportunity> getOpportunitiesByIds(Set<Id> ids) {
		return [
			SELECT
				Id,
				Account.Name,
				Building_Height_ft__c,
				CloseDate,
				Design_Revision__c,
				Existing_or_new_construction__c,
				Maximum_System_Weight_Limit_lbs__c,
				Module_Quantity_F__c,
				Module_Wattage_W__c,
				Name,
				Panel_Orientation__c,
				Panel_Tilt__c,
				Parapet_Height_in__c,
				Parapet_Width_in__c,
				Planned_Install_Date__c,
				Point_Load_Limit_psf__c,
				Product_Line__c,
				Project_Notes__c,
				Project_Wattage_kW__c,
				Roof_Pitch__c,
				Roof_Surface__c,
				Setback_Distance_ft__c,
				StageName,
				Structural_Load_Limit_psf__c,
				System_Configuration__c,
				System_Type__c
			FROM Opportunity
			WHERE Id IN :ids
		];
	}

	public static Opportunity getOpportunityById(Id id) {
		List<Opportunity> records = getOpportunitiesByIds(new Set<Id>{ id });
		return records.isEmpty() ? null : records[0];
	}

	// The fields an active Design Revision mirrors onto its Opportunity
	// (DesignRevisionService.SYNCED_FIELDS), for Opportunities in the given stage.
	public static List<Opportunity> getSyncedFieldsByIdsAndStage(Set<Id> ids, String stageName) {
		return [
			SELECT
				Id,
				Array_Azimuth__c,
				Ballast_Block_Specification__c,
				Building_Height_ft__c,
				Code_Standard__c,
				DesignPreference__c,
				Existing_or_new_construction__c,
				Exposure_Category__c,
				Ground_Slope__c,
				Landfill_Location__c,
				Maximum_System_Weight_Limit_lbs__c,
				Module_Length_mm__c,
				Module_Manufacturer__c,
				Module_Model_Number__c,
				Module_Thickness_mm__c,
				Module_Wattage__c,
				Module_Wattage_W__c,
				Module_Weight_lbs__c,
				Module_Width_mm__c,
				Panel_Orientation__c,
				Panel_Tilt__c,
				Parapet_Height_in__c,
				Parapet_Width_in__c,
				Planned_Install_Date__c,
				Point_Load_Limit_psf__c,
				Priority__c,
				Product_Line__c,
				ProjectName__c,
				Project_Wattage_kW__c,
				Risk_Category__c,
				Roof_Pitch__c,
				Roof_Surface__c,
				Setback_Distance_ft__c,
				Structural_Load_Limit_psf__c,
				System_Configuration__c,
				System_Type__c,
				Total_Attachments__c,
				UL_3741_compliance__c,
				Wind_Speed_mph__c
			FROM Opportunity
			WHERE Id IN :ids AND StageName = :stageName
		];
	}

	public static List<Opportunity> getActiveRevisionInfoByIds(Set<Id> ids) {
		return [
			SELECT
				Id,
				Design_Revision__c,
				Design_Revision__r.Project_Wattage_kW__c
			FROM Opportunity
			WHERE Id IN :ids
		];
	}
}
