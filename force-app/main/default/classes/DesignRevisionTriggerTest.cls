@IsTest
private class DesignRevisionTriggerTest {
	private static final String OPP_NAME = 'Test Solar Project';
	private static final String OPP_STAGE = 'Prospecting';
	private static final Integer OPP_CLOSE_DAYS = 30;

	private static final String BULK_OPP_1_NAME = 'Bulk Opp 1';
	private static final String BULK_OPP_2_NAME = 'Bulk Opp 2';

	private static final Integer REV_BUILDING_HEIGHT = 20;
	private static final Integer REV_MODULE_WATTAGE = 400;
	private static final String REV_MODULE_WATTAGE_PICKLIST = '400';
	private static final String REV_REASON = '--';
	private static final String REV_REASON_PEGASUS = 'Pegasus Revision';
	private static final String REV_NUMBER = '00';

	private static final String REV_SYSTEM_TYPE = 'Pitched Roof';
	private static final String REV_PANEL_TILT = '5°';
	private static final String REV_ROOF_SURFACE = 'Membrane';
	private static final Integer REV_PLANNED_INSTALL_DAYS = 60;

	private static final String REV_SYSTEM_TYPE_FLAT = 'Flat Roof';

	private static final Integer BULK_REVISION_COUNT = 200;

	private static final String DESIGN_STAGE = 'Design';
	private static final String DESIGN_OPP_NAME = 'Design Stage Opp';
	private static final Decimal OPP_MODULE_THICKNESS = 3.25;
	private static final Integer BULK_DESIGN_OPP_COUNT = 25;

	private static final String CDL_SHARE_TYPE = 'V';
	private static final String CDL_VISIBILITY = 'AllUsers';

	@TestSetup
	static void setup() {
		insert new Opportunity(
			Name = OPP_NAME,
			StageName = OPP_STAGE,
			CloseDate = Date.today().addDays(OPP_CLOSE_DAYS)
		);
	}

	@IsTest
	static void testActivation_copiesAllFieldsToOpportunity() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 8.0);
		rev.System_Type__c = REV_SYSTEM_TYPE;
		rev.Panel_Tilt__c = REV_PANEL_TILT;
		rev.Roof_Surface__c = REV_ROOF_SURFACE;
		rev.Planned_Install_Date__c = Date.today().addDays(REV_PLANNED_INSTALL_DAYS);
		insert rev;

		Test.startTest();
		rev.Is_Active__c = true;
		update rev;
		Test.stopTest();

		Opportunity result = [
			SELECT
				Design_Revision__c,
				Module_Quantity_F__c,
				Project_Wattage_kW__c,
				System_Type__c,
				Panel_Tilt__c,
				Roof_Surface__c,
				Planned_Install_Date__c
			FROM Opportunity
			WHERE Id = :opp.Id
		];

		Assert.areEqual(rev.Id, result.Design_Revision__c, 'Lookup should point to active revision');
		Assert.areEqual('20', result.Module_Quantity_F__c, 'Module_Quantity_F__c should reflect copied wattage');
		Assert.areEqual(8.0, result.Project_Wattage_kW__c, 'Project_Wattage_kW__c should be copied');
		Assert.areEqual(REV_SYSTEM_TYPE, result.System_Type__c, 'System_Type__c should be copied');
		Assert.areEqual(REV_PANEL_TILT, result.Panel_Tilt__c, 'Panel_Tilt__c should be copied');
		Assert.areEqual(REV_ROOF_SURFACE, result.Roof_Surface__c, 'Roof_Surface__c should be copied');
		Assert.areEqual(Date.today().addDays(REV_PLANNED_INSTALL_DAYS), result.Planned_Install_Date__c, 'Planned_Install_Date__c should be copied');
	}

	@IsTest
	static void testActivation_deactivatesOtherRevisions() {
		Opportunity opp = getOpp();
		Design_Revision__c rev1 = buildRevision(opp.Id, 4.0);
		Design_Revision__c rev2 = buildRevision(opp.Id, 8.0);
		insert new List<Design_Revision__c>{ rev1, rev2 };

		rev1.Is_Active__c = true;
		update rev1;

		Test.startTest();
		rev2.Is_Active__c = true;
		update rev2;
		Test.stopTest();

		Map<Id, Design_Revision__c> revMap = new Map<Id, Design_Revision__c>(
			[SELECT Id, Is_Active__c FROM Design_Revision__c WHERE Opportunity__c = :opp.Id]
		);

		Assert.isFalse(revMap.get(rev1.Id).Is_Active__c, 'Rev1 should be deactivated after Rev2 activated');
		Assert.isTrue(revMap.get(rev2.Id).Is_Active__c, 'Rev2 should remain active');
	}

	@IsTest
	static void testActivation_deactivatesMultipleOtherRevisions() {
		Opportunity opp = getOpp();
		Design_Revision__c rev1 = buildRevision(opp.Id, 4.0);
		Design_Revision__c rev2 = buildRevision(opp.Id, 8.0);
		Design_Revision__c rev3 = buildRevision(opp.Id, 12.0);
		insert new List<Design_Revision__c>{ rev1, rev2, rev3 };

		rev1.Is_Active__c = true;
		update rev1;
		rev2.Is_Active__c = true;
		update rev2;

		Test.startTest();
		rev3.Is_Active__c = true;
		update rev3;
		Test.stopTest();

		Map<Id, Design_Revision__c> revMap = new Map<Id, Design_Revision__c>(
			[SELECT Id, Is_Active__c FROM Design_Revision__c WHERE Opportunity__c = :opp.Id]
		);

		Assert.isFalse(revMap.get(rev1.Id).Is_Active__c, 'Rev1 should be deactivated');
		Assert.isFalse(revMap.get(rev2.Id).Is_Active__c, 'Rev2 should be deactivated');
		Assert.isTrue(revMap.get(rev3.Id).Is_Active__c, 'Rev3 should be the only active revision');
	}

	@IsTest
	static void testActivation_linksRevisionFilesToOpportunity() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 6.0);
		insert rev;

		ContentVersion cv = insertFile('Design Drawing');
		linkFileToRecord(cv.ContentDocumentId, rev.Id);

		Test.startTest();
		rev.Is_Active__c = true;
		update rev;
		Test.stopTest();

		Set<Id> oppDocIds = getLinkedDocIds(opp.Id);
		Assert.isTrue(oppDocIds.contains(cv.ContentDocumentId), 'Revision file should be linked to Opportunity');
	}

	@IsTest
	static void testActivation_linksMultipleFilesToOpportunity() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 6.0);
		insert rev;

		ContentVersion cv1 = insertFile('Drawing A');
		ContentVersion cv2 = insertFile('Drawing B');
		linkFileToRecord(cv1.ContentDocumentId, rev.Id);
		linkFileToRecord(cv2.ContentDocumentId, rev.Id);

		Test.startTest();
		rev.Is_Active__c = true;
		update rev;
		Test.stopTest();

		Set<Id> oppDocIds = getLinkedDocIds(opp.Id);
		Assert.isTrue(oppDocIds.contains(cv1.ContentDocumentId), 'First file should be linked to Opportunity');
		Assert.isTrue(oppDocIds.contains(cv2.ContentDocumentId), 'Second file should be linked to Opportunity');
	}

	@IsTest
	static void testReactivation_replacesOldFilesWithNewOnes() {
		Opportunity opp = getOpp();
		Design_Revision__c rev1 = buildRevision(opp.Id, 4.0);
		Design_Revision__c rev2 = buildRevision(opp.Id, 8.0);
		insert new List<Design_Revision__c>{ rev1, rev2 };

		ContentVersion cv1 = insertFile('Rev1 Drawing');
		ContentVersion cv2 = insertFile('Rev2 Drawing');
		linkFileToRecord(cv1.ContentDocumentId, rev1.Id);
		linkFileToRecord(cv2.ContentDocumentId, rev2.Id);

		rev1.Is_Active__c = true;
		update rev1;

		Test.startTest();
		rev2.Is_Active__c = true;
		update rev2;
		Test.stopTest();

		Set<Id> oppDocIds = getLinkedDocIds(opp.Id);
		Assert.isFalse(oppDocIds.contains(cv1.ContentDocumentId), 'Rev1 file should be removed from Opportunity');
		Assert.isTrue(oppDocIds.contains(cv2.ContentDocumentId), 'Rev2 file should be linked to Opportunity');
	}

	@IsTest
	static void testReactivation_byNonOwnerDesigner_replacesFilesWithoutAccessError() {
		Opportunity opp = getOpp();
		Design_Revision__c rev1 = buildRevision(opp.Id, 4.0);
		Design_Revision__c rev2 = buildRevision(opp.Id, 8.0);
		insert new List<Design_Revision__c>{ rev1, rev2 };

		// File owned by the running (admin) user, mirrored to the Opportunity by activating rev1.
		ContentVersion cv1 = insertFile('Rev1 Drawing');
		linkFileToRecord(cv1.ContentDocumentId, rev1.Id);
		rev1.Is_Active__c = true;
		update rev1;
		Assert.isTrue(getLinkedDocIds(opp.Id).contains(cv1.ContentDocumentId), 'Setup: rev1 file should be on the Opportunity');

		User designer = createDesigner();
		// Opportunity is Public Read Only; in the org Designers get Edit through a sharing rule.
		// A freshly inserted test user is not yet in that group, so grant the same access explicitly.
		insert new OpportunityShare(
			OpportunityId = opp.Id,
			UserOrGroupId = designer.Id,
			OpportunityAccessLevel = 'Edit',
			RowCause = 'Manual'
		);
		Exception caught;
		Test.startTest();
		System.runAs(designer) {
			try {
				Design_Revision__c toActivate = new Design_Revision__c(Id = rev2.Id, Is_Active__c = true);
				update toActivate;
			} catch (Exception e) {
				caught = e;
			}
		}
		Test.stopTest();

		Assert.isNull(caught, 'A designer who does not own the file must be able to activate a revision: ' + caught);
		Assert.isFalse(getLinkedDocIds(opp.Id).contains(cv1.ContentDocumentId), 'Rev1 file should be removed from Opportunity');
	}

	@IsTest
	static void testReactivation_fileSharedByBothRevisions_staysLinked() {
		Opportunity opp = getOpp();
		Design_Revision__c rev1 = buildRevision(opp.Id, 4.0);
		Design_Revision__c rev2 = buildRevision(opp.Id, 8.0);
		insert new List<Design_Revision__c>{ rev1, rev2 };

		ContentVersion shared = insertFile('Shared Drawing');
		ContentVersion onlyRev1 = insertFile('Only Rev1');
		linkFileToRecord(shared.ContentDocumentId, rev1.Id);
		linkFileToRecord(shared.ContentDocumentId, rev2.Id);
		linkFileToRecord(onlyRev1.ContentDocumentId, rev1.Id);

		rev1.Is_Active__c = true;
		update rev1;

		Test.startTest();
		rev2.Is_Active__c = true;
		update rev2;
		Test.stopTest();

		Set<Id> oppDocIds = getLinkedDocIds(opp.Id);
		Assert.isTrue(oppDocIds.contains(shared.ContentDocumentId), 'File shared with the new active revision should stay on the Opportunity');
		Assert.isFalse(oppDocIds.contains(onlyRev1.ContentDocumentId), 'File only on the old revision should be removed');
		Assert.areEqual(
			1,
			[SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :opp.Id AND ContentDocumentId = :shared.ContentDocumentId],
			'Shared file must be linked exactly once'
		);
	}

	@IsTest
	static void testActivation_onInsert_withIsActiveTrue() {
		Opportunity opp = getOpp();

		Test.startTest();
		Design_Revision__c rev = buildRevision(opp.Id, 10.0);
		rev.Is_Active__c = true;
		insert rev;
		Test.stopTest();

		Opportunity result = [SELECT Design_Revision__c, Module_Quantity_F__c FROM Opportunity WHERE Id = :opp.Id];
		Assert.areEqual(rev.Id, result.Design_Revision__c, 'Lookup should be set on insert');
		Assert.areEqual('25', result.Module_Quantity_F__c, 'Fields should be reflected on insert');
	}

	@IsTest
	static void testNoActivation_doesNotCopyFields() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 12.0);
		insert rev;

		Test.startTest();
		rev.System_Type__c = REV_SYSTEM_TYPE_FLAT;
		update rev;
		Test.stopTest();

		Opportunity result = [SELECT System_Type__c FROM Opportunity WHERE Id = :opp.Id];
		Assert.areNotEqual(REV_SYSTEM_TYPE_FLAT, result.System_Type__c, 'Fields should not be copied when Is_Active__c stays false');
	}

	@IsTest
	static void testBulkActivation_acrossMultipleOpportunities() {
		List<Opportunity> opps = new List<Opportunity>{
			new Opportunity(Name = BULK_OPP_1_NAME, StageName = OPP_STAGE, CloseDate = Date.today().addDays(OPP_CLOSE_DAYS)),
			new Opportunity(Name = BULK_OPP_2_NAME, StageName = OPP_STAGE, CloseDate = Date.today().addDays(OPP_CLOSE_DAYS))
		};
		insert opps;

		List<Design_Revision__c> revisions = new List<Design_Revision__c>{
			buildRevision(opps[0].Id, 4.0),
			buildRevision(opps[1].Id, 8.0)
		};
		insert revisions;

		Test.startTest();
		revisions[0].Is_Active__c = true;
		revisions[1].Is_Active__c = true;
		update revisions;
		Test.stopTest();

		Map<Id, Opportunity> oppMap = new Map<Id, Opportunity>(
			[SELECT Id, Design_Revision__c, Module_Quantity_F__c FROM Opportunity WHERE Id IN :opps]
		);

		Assert.areEqual(revisions[0].Id, oppMap.get(opps[0].Id).Design_Revision__c, 'Opp1 lookup should be set');
		Assert.areEqual('10', oppMap.get(opps[0].Id).Module_Quantity_F__c, 'Opp1 qty should be reflected');
		Assert.areEqual(revisions[1].Id, oppMap.get(opps[1].Id).Design_Revision__c, 'Opp2 lookup should be set');
		Assert.areEqual('20', oppMap.get(opps[1].Id).Module_Quantity_F__c, 'Opp2 qty should be reflected');
	}

	@IsTest
	static void testActivation_alreadyActive_noRedundantProcessing() {
		// Insert revision as active → activates on insert, formula Module_Quantity_F__c = '25' (10kW / 400W)
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 10.0);
		rev.Is_Active__c = true;
		insert rev;

		Opportunity afterInsert = [SELECT Module_Quantity_F__c FROM Opportunity WHERE Id = :opp.Id];
		Assert.areEqual('25', afterInsert.Module_Quantity_F__c, 'Fields should be reflected on initial activation');

		Test.startTest();
		// Update a non-activation field — Is_Active__c stays true (wasActive = true → not re-activated)
		rev.Revision_Reason__c = 'Pegasus Revision';
		update rev;
		Test.stopTest();

		Opportunity afterUpdate = [SELECT Module_Quantity_F__c FROM Opportunity WHERE Id = :opp.Id];
		Assert.areEqual(
			'25',
			afterUpdate.Module_Quantity_F__c,
			'Opportunity fields should not be overwritten when revision was already active'
		);
	}

	@IsTest
	static void testActiveRevisionEdit_propagatesSyncedFieldsToOpportunity() {
		// Reproduces the reported bug: module dimensions are populated on a revision
		// AFTER it was set active and must still flow through to the Opportunity.
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 10.0);
		rev.Is_Active__c = true;
		insert rev;

		Opportunity afterActivation = [
			SELECT Module_Length_mm__c, Module_Width_mm__c, Module_Weight_lbs__c, Module_Thickness_mm__c
			FROM Opportunity WHERE Id = :opp.Id
		];
		Assert.areEqual(null, afterActivation.Module_Length_mm__c, 'Dimensions should be empty before being filled');

		Test.startTest();
		rev.Module_Length_mm__c = 2278;
		rev.Module_Width_mm__c = 1134;
		rev.Module_Weight_lbs__c = 70.11;
		rev.Module_Thickness_mm__c = 3.25;
		update rev;
		Test.stopTest();

		Opportunity afterEdit = [
			SELECT Module_Length_mm__c, Module_Width_mm__c, Module_Weight_lbs__c, Module_Thickness_mm__c
			FROM Opportunity WHERE Id = :opp.Id
		];
		Assert.areEqual(2278, afterEdit.Module_Length_mm__c, 'Module Length should propagate after edit');
		Assert.areEqual(1134, afterEdit.Module_Width_mm__c, 'Module Width should propagate after edit');
		Assert.areEqual(70.11, afterEdit.Module_Weight_lbs__c, 'Module Weight should propagate after edit');
		Assert.areEqual(3.25, afterEdit.Module_Thickness_mm__c, 'Module Thickness should propagate after edit');
	}

	@IsTest
	static void testInactiveRevisionEdit_doesNotPropagate() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 10.0);
		insert rev;

		Test.startTest();
		rev.Module_Length_mm__c = 2278;
		update rev;
		Test.stopTest();

		Opportunity result = [SELECT Module_Length_mm__c FROM Opportunity WHERE Id = :opp.Id];
		Assert.areEqual(null, result.Module_Length_mm__c, 'Edits to an inactive revision must not propagate');
	}

	@IsTest
	static void testBuildNames_setsNameOnInsertAndRevisionNumberChange() {
		Opportunity opp = getOpp();

		Test.startTest();
		Design_Revision__c rev = buildRevision(opp.Id, 4.0);
		insert rev;
		Test.stopTest();

		Design_Revision__c afterInsert = [SELECT Id, Name FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.isTrue(
			afterInsert.Name.contains('00'),
			'Name should contain revision number after insert: ' + afterInsert.Name
		);

		rev.Revision_Number__c = '01';
		rev.Revision_Reason__c = REV_REASON_PEGASUS;
		update rev;

		Design_Revision__c afterUpdate = [SELECT Id, Name FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.isTrue(
			afterUpdate.Name.contains('REV01'),
			'Name should update when Revision_Number__c changes: ' + afterUpdate.Name
		);
	}

	@IsTest
	static void testCreateNewRevision_clonesFieldsAndSetsParent() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 8.0);
		rev.System_Type__c = REV_SYSTEM_TYPE;
		rev.Panel_Tilt__c = REV_PANEL_TILT;
		rev.Roof_Surface__c = REV_ROOF_SURFACE;
		insert rev;

		Test.startTest();
		Id newRevId = DesignRevisionService.createNewRevision(rev.Id, REV_REASON_PEGASUS, 'Some notes');
		Test.stopTest();

		Design_Revision__c newRev = [
			SELECT
				Id,
				Name,
				Opportunity__c,
				Parent_Revision__c,
				Revision_Number__c,
				Revision_Reason__c,
				Project_Notes__c,
				Is_Active__c,
				Status__c,
				Module_Quantity_F__c,
				System_Type__c,
				Panel_Tilt__c,
				Roof_Surface__c
			FROM Design_Revision__c
			WHERE Id = :newRevId
		];

		Assert.areEqual(opp.Id, newRev.Opportunity__c, 'Should be linked to same Opportunity');
		Assert.areEqual(rev.Id, newRev.Parent_Revision__c, 'Parent should be original revision');
		Assert.areEqual('01', newRev.Revision_Number__c, 'Next revision number should be 01');
		Assert.areEqual(REV_REASON_PEGASUS, newRev.Revision_Reason__c, 'Revision reason should be set');
		Assert.areEqual('Some notes', newRev.Project_Notes__c, 'Project notes should be set');
		Assert.isFalse(newRev.Is_Active__c, 'New revision should not be active');
		Assert.areEqual(Constants.DESIGN_REVISION_STATUS_NEW, newRev.Status__c, 'Status should be New');
		Assert.areEqual('20', newRev.Module_Quantity_F__c, 'Module_Quantity_F__c should reflect wattage');
		Assert.areEqual(REV_SYSTEM_TYPE, newRev.System_Type__c, 'System_Type__c should be cloned');
		Assert.areEqual(REV_PANEL_TILT, newRev.Panel_Tilt__c, 'Panel_Tilt__c should be cloned');
		Assert.areEqual(REV_ROOF_SURFACE, newRev.Roof_Surface__c, 'Roof_Surface__c should be cloned');
		Assert.isTrue(newRev.Name.contains('REV01'), 'Name should contain REV01');
	}

	@IsTest
	static void testCreateNewRevision_invocable_returnsNewRevisionId() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 4.0);
		insert rev;

		CreateDesignRevisionInvocable.Request req = new CreateDesignRevisionInvocable.Request();
		req.revisionId = rev.Id;
		req.revisionReason = REV_REASON_PEGASUS;
		req.projectNotes = null;

		Test.startTest();
		List<CreateDesignRevisionInvocable.Result> results = CreateDesignRevisionInvocable.createNewRevision(
			new List<CreateDesignRevisionInvocable.Request>{ req }
		);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should return one result');
		Assert.isNotNull(results[0].newRevisionId, 'New revision Id should not be null');

		Design_Revision__c newRev = [
			SELECT Revision_Number__c, Parent_Revision__c
			FROM Design_Revision__c
			WHERE Id = :results[0].newRevisionId
		];
		Assert.areEqual('01', newRev.Revision_Number__c, 'Revision number should be 01');
		Assert.areEqual(rev.Id, newRev.Parent_Revision__c, 'Parent should be set');
	}

	@IsTest
	static void testAssignTo_setOnStatusChangeToAssigned_andClonedToNewRevision() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 6.0);
		insert rev;

		Design_Revision__c afterInsert = [SELECT Assign_To__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.isNull(afterInsert.Assign_To__c, 'Assign_To__c should not be set before status change');

		Test.startTest();
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		update rev;
		Test.stopTest();

		Design_Revision__c afterAssign = [SELECT Assign_To__c, Status__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.areEqual(UserInfo.getUserId(), afterAssign.Assign_To__c, 'Assign_To__c should be set to the current user when Status changes to Assigned');

		Id newRevId = DesignRevisionService.createNewRevision(rev.Id, REV_REASON_PEGASUS, null);
		Design_Revision__c newRev = [SELECT Assign_To__c FROM Design_Revision__c WHERE Id = :newRevId];
		Assert.areEqual(UserInfo.getUserId(), newRev.Assign_To__c, 'Assign_To__c should be cloned to the new revision');
	}

	@IsTest
	static void testStatusSync_quoteAndClosedUpdateOpportunityStage() {
		List<Opportunity> opps = new List<Opportunity>{
			new Opportunity(Name = 'Sync Opp Quote', StageName = OPP_STAGE, CloseDate = Date.today().addDays(OPP_CLOSE_DAYS)),
			new Opportunity(Name = 'Sync Opp Closed', StageName = OPP_STAGE, CloseDate = Date.today().addDays(OPP_CLOSE_DAYS)),
			new Opportunity(Name = 'Sync Opp Already Quote', StageName = 'Quote', CloseDate = Date.today().addDays(OPP_CLOSE_DAYS))
		};
		insert opps;

		Design_Revision__c revQuote = buildRevision(opps[0].Id, 4.0);
		Design_Revision__c revClosed = buildRevision(opps[1].Id, 6.0);
		Design_Revision__c revAlreadyQuote = buildRevision(opps[2].Id, 8.0);
		insert new List<Design_Revision__c>{ revQuote, revClosed, revAlreadyQuote };

		revQuote.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		revClosed.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		revAlreadyQuote.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		update new List<Design_Revision__c>{ revQuote, revClosed, revAlreadyQuote };

		Test.startTest();
		revQuote.Status__c = Constants.DESIGN_REVISION_STATUS_QUOTE;
		revClosed.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;
		revAlreadyQuote.Status__c = Constants.DESIGN_REVISION_STATUS_QUOTE;
		update new List<Design_Revision__c>{ revQuote, revClosed, revAlreadyQuote };
		Test.stopTest();

		Map<Id, Opportunity> result = new Map<Id, Opportunity>(
			[SELECT Id, StageName FROM Opportunity WHERE Id IN :opps]
		);
		Assert.areEqual(Constants.OPPORTUNITY_STAGE_QUOTE, result.get(opps[0].Id).StageName, 'Opp StageName should be set to Quote when DR Status changes to Quote');
		Assert.areEqual(Constants.OPPORTUNITY_STAGE_OFFERED, result.get(opps[1].Id).StageName, 'Opp StageName should be set to Offered when DR Status changes to Closed');
		Assert.areEqual(Constants.OPPORTUNITY_STAGE_QUOTE, result.get(opps[2].Id).StageName, 'Opp StageName should remain Quote when already Quote');
	}

	@IsTest
	static void testClosedDate_stampedOnStatusChangeToClosed() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 5.0);
		insert rev;

		rev.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		update rev;

		Design_Revision__c beforeClose = [SELECT Closed_Date__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.isNull(beforeClose.Closed_Date__c, 'Closed_Date__c should be empty before the revision is closed');

		Test.startTest();
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;
		update rev;
		Test.stopTest();

		Design_Revision__c afterClose = [SELECT Closed_Date__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.areEqual(Date.today(), afterClose.Closed_Date__c, 'Closed_Date__c should be stamped with today when Status changes to Closed');
	}

	@IsTest
	static void testClosedDate_stampedOnInsertWhenCreatedClosed() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 5.0);
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;

		Test.startTest();
		insert rev;
		Test.stopTest();

		Design_Revision__c result = [SELECT Closed_Date__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.areEqual(Date.today(), result.Closed_Date__c, 'Closed_Date__c should be stamped when a revision is created already Closed');
	}

	@IsTest
	static void testClosedDate_clearedWhenRevisionReopened() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 5.0);
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;
		insert rev;

		Test.startTest();
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		update rev;
		Test.stopTest();

		Design_Revision__c result = [SELECT Closed_Date__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.isNull(result.Closed_Date__c, 'Closed_Date__c should be cleared when the revision leaves the Closed status');
	}

	@IsTest
	static void testClosedDate_notOverwrittenByLaterEditsWhileClosed() {
		Opportunity opp = getOpp();
		Design_Revision__c rev = buildRevision(opp.Id, 5.0);
		rev.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;
		insert rev;

		Date stampedOn = Date.today().addDays(-10);
		rev.Closed_Date__c = stampedOn;
		update rev;

		Test.startTest();
		rev.Project_Notes__c = 'Edited while already closed';
		update rev;
		Test.stopTest();

		Design_Revision__c result = [SELECT Closed_Date__c FROM Design_Revision__c WHERE Id = :rev.Id];
		Assert.areEqual(stampedOn, result.Closed_Date__c, 'Closed_Date__c should not be re-stamped when an already closed revision is edited');
	}

	@IsTest
	static void testClosedDate_bulkStampAcrossRevisions() {
		Opportunity opp = getOpp();
		List<Design_Revision__c> revisions = new List<Design_Revision__c>();
		for (Integer i = 0; i < BULK_REVISION_COUNT; i++) {
			revisions.add(buildRevision(opp.Id, 5.0));
		}
		insert revisions;

		for (Design_Revision__c rev : revisions) {
			rev.Status__c = Constants.DESIGN_REVISION_STATUS_ASSIGNED;
		}
		update revisions;

		for (Design_Revision__c rev : revisions) {
			rev.Status__c = Constants.DESIGN_REVISION_STATUS_CLOSED;
		}

		Test.startTest();
		update revisions;
		Test.stopTest();

		List<Design_Revision__c> result = [
			SELECT Closed_Date__c
			FROM Design_Revision__c
			WHERE Id IN :revisions AND Closed_Date__c = TODAY
		];
		Assert.areEqual(BULK_REVISION_COUNT, result.size(), 'Every revision closed in the same transaction should be stamped');
	}

	private static Set<Id> getLinkedDocIds(Id recordId) {
		Set<Id> result = new Set<Id>();
		for (ContentDocumentLink cdl : [SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :recordId]) {
			result.add(cdl.ContentDocumentId);
		}
		return result;
	}

	@IsTest
	static void testFirstRevision_inDesignStage_isActivated() {
		Test.startTest();
		Opportunity opp = buildDesignOpp(DESIGN_OPP_NAME);
		insert opp;
		Test.stopTest();

		Design_Revision__c rev = [
			SELECT Id, Is_Active__c, Module_Thickness_mm__c
			FROM Design_Revision__c
			WHERE Opportunity__c = :opp.Id
		];
		Assert.isTrue(rev.Is_Active__c, 'The revision created by the flow should be active');
		Assert.areEqual(OPP_MODULE_THICKNESS, rev.Module_Thickness_mm__c, 'Blank fields should be filled from the Opportunity');

		Opportunity result = [
			SELECT Design_Revision__c, Active_Revision_Number__c, Module_Thickness_mm__c
			FROM Opportunity
			WHERE Id = :opp.Id
		];
		Assert.areEqual(rev.Id, result.Design_Revision__c, 'Opportunity should point at the first revision');
		Assert.areEqual(REV_NUMBER, result.Active_Revision_Number__c, 'Active revision number should be set');
		Assert.areEqual(OPP_MODULE_THICKNESS, result.Module_Thickness_mm__c, 'Activation should not erase the Opportunity value');
	}

	@IsTest
	static void testFirstRevision_onLeadConversion_isActivated() {
		Lead prospect = new Lead(
			LastName = 'Conversion Lead',
			Company = 'Conversion Company',
			Distributor_Type__c = 'Direct'
		);
		insert prospect;
		Database.LeadConvert conversion = new Database.LeadConvert();
		conversion.setLeadId(prospect.Id);
		conversion.setConvertedStatus(
			[SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1].MasterLabel
		);

		Test.startTest();
		Database.LeadConvertResult converted = Database.convertLead(conversion);
		Test.stopTest();

		Design_Revision__c rev = [
			SELECT Id, Is_Active__c
			FROM Design_Revision__c
			WHERE Opportunity__c = :converted.getOpportunityId()
		];
		Assert.isTrue(rev.Is_Active__c, 'The first revision should be active after Lead conversion');
		Assert.areEqual(
			rev.Id,
			[SELECT Design_Revision__c FROM Opportunity WHERE Id = :converted.getOpportunityId()].Design_Revision__c,
			'Converted Opportunity should point at the first revision'
		);
	}

	@IsTest
	static void testSecondRevision_staysInactive() {
		Opportunity opp = buildDesignOpp(DESIGN_OPP_NAME);
		insert opp;
		Id firstRevisionId = [SELECT Id FROM Design_Revision__c WHERE Opportunity__c = :opp.Id].Id;

		Test.startTest();
		Design_Revision__c later = buildRevision(opp.Id, 6.0);
		insert later;
		Test.stopTest();

		Assert.isFalse(
			[SELECT Is_Active__c FROM Design_Revision__c WHERE Id = :later.Id].Is_Active__c,
			'Later revisions are activated by hand'
		);
		Assert.areEqual(
			firstRevisionId,
			[SELECT Design_Revision__c FROM Opportunity WHERE Id = :opp.Id].Design_Revision__c,
			'Opportunity should still point at the first revision'
		);
	}

	@IsTest
	static void testFirstRevision_outsideDesignStage_staysInactive() {
		Opportunity opp = getOpp();

		Test.startTest();
		Design_Revision__c rev = buildRevision(opp.Id, 6.0);
		insert rev;
		Test.stopTest();

		Assert.isFalse(
			[SELECT Is_Active__c FROM Design_Revision__c WHERE Id = :rev.Id].Is_Active__c,
			'Revision of an Opportunity outside Design should not be activated'
		);
		Assert.isNull([SELECT Design_Revision__c FROM Opportunity WHERE Id = :opp.Id].Design_Revision__c);
	}

	@IsTest
	static void testFirstRevision_sameBatch_activatesOnlyOne() {
		Opportunity opp = buildDesignOpp(DESIGN_OPP_NAME);
		insert opp;
		delete [SELECT Id FROM Design_Revision__c WHERE Opportunity__c = :opp.Id];
		List<Design_Revision__c> revisions = new List<Design_Revision__c>{
			buildRevision(opp.Id, 4.0),
			buildRevision(opp.Id, 8.0)
		};

		Test.startTest();
		insert revisions;
		Test.stopTest();

		Map<Id, Design_Revision__c> result = new Map<Id, Design_Revision__c>(
			[SELECT Id, Is_Active__c FROM Design_Revision__c WHERE Opportunity__c = :opp.Id]
		);
		Assert.isTrue(result.get(revisions[0].Id).Is_Active__c, 'First revision of the batch should be active');
		Assert.isFalse(result.get(revisions[1].Id).Is_Active__c, 'Only one revision should be active');
	}

	@IsTest
	static void testFirstRevision_bulk() {
		List<Opportunity> opps = new List<Opportunity>();
		for (Integer i = 0; i < BULK_DESIGN_OPP_COUNT; i++) {
			opps.add(buildDesignOpp(DESIGN_OPP_NAME + ' ' + i));
		}

		Test.startTest();
		insert opps;
		Test.stopTest();

		Assert.areEqual(
			BULK_DESIGN_OPP_COUNT,
			[SELECT COUNT() FROM Opportunity WHERE Id IN :opps AND Design_Revision__c != null],
			'Every Opportunity should point at its first revision'
		);
	}

	private static Opportunity buildDesignOpp(String name) {
		return new Opportunity(
			Name = name,
			StageName = DESIGN_STAGE,
			CloseDate = Date.today().addDays(OPP_CLOSE_DAYS),
			Module_Thickness_mm__c = OPP_MODULE_THICKNESS
		);
	}

	private static Opportunity getOpp() {
		return [SELECT Id FROM Opportunity LIMIT 1];
	}

	private static Design_Revision__c buildRevision(Id oppId, Decimal wattageKw) {
		return new Design_Revision__c(
			Opportunity__c = oppId,
			Building_Height_ft__c = REV_BUILDING_HEIGHT,
			Module_Wattage__c = REV_MODULE_WATTAGE_PICKLIST,
			Module_Wattage_W__c = REV_MODULE_WATTAGE,
			Project_Wattage_kW__c = wattageKw,
			Revision_Reason__c = REV_REASON,
			Revision_Number__c = REV_NUMBER
		);
	}

	private static User createDesigner() {
		Profile designerProfile = [SELECT Id FROM Profile WHERE Name = 'Pegasus Designer' LIMIT 1];
		String uniqueKey = 'dsgn' + String.valueOf(Math.abs(Crypto.getRandomInteger()));
		User designer = new User(
			FirstName = 'Test',
			LastName = 'Designer',
			Alias = uniqueKey.left(8),
			Email = uniqueKey + '@example.com',
			Username = uniqueKey + '@example.com.designer',
			ProfileId = designerProfile.Id,
			TimeZoneSidKey = 'America/New_York',
			LocaleSidKey = 'en_US',
			EmailEncodingKey = 'UTF-8',
			LanguageLocaleKey = 'en_US'
		);
		// Setup object DML next to non-setup DML in one transaction needs a runAs wrapper.
		System.runAs(new User(Id = UserInfo.getUserId())) {
			insert designer;
		}
		return designer;
	}

	private static ContentVersion insertFile(String title) {
		ContentVersion cv = new ContentVersion(
			Title = title,
			PathOnClient = title + '.txt',
			VersionData = Blob.valueOf(Test.isRunningTest() ? 'unit test' : title),
			IsMajorVersion = true
		);
		insert cv;
		return [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
	}

	private static void linkFileToRecord(Id contentDocumentId, Id recordId) {
		insert new ContentDocumentLink(
			ContentDocumentId = contentDocumentId,
			LinkedEntityId = recordId,
			ShareType = CDL_SHARE_TYPE,
			Visibility = CDL_VISIBILITY
		);
	}
}
