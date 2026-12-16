@IsTest
private class LeadTriggerHandlerTest {

	private static final String LEAD_STREET = '123 Solar Ave';
	private static final String LEAD_CITY = 'Phoenix';
	private static final String LEAD_STATE = 'Arizona';
	private static final String LEAD_POSTAL = '85001';
	private static final String LEAD_COUNTRY = 'United States';

	private static Lead buildLead(String suffix) {
		return new Lead(
			FirstName = 'Test',
			LastName = 'Lead ' + suffix,
			Company = 'Acme ' + suffix,
			Status = 'New',
			Distributor_Type__c = 'Direct',
			Street = LEAD_STREET,
			City = LEAD_CITY,
			State = LEAD_STATE,
			PostalCode = LEAD_POSTAL,
			Country = LEAD_COUNTRY
		);
	}

	private static Database.LeadConvertResult convert(Lead l, Id existingAccountId) {
		Database.LeadConvert lc = new Database.LeadConvert();
		lc.setLeadId(l.Id);
		LeadStatus convertedStatus = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1];
		lc.setConvertedStatus(convertedStatus.MasterLabel);
		if (existingAccountId != null) {
			lc.setAccountId(existingAccountId);
		}
		return Database.convertLead(lc);
	}

	@IsTest
	static void convert_newAccount_clearsBillingAndPopulatesOpportunity() {
		Lead l = buildLead('new');
		insert l;

		Test.startTest();
		Database.LeadConvertResult result = convert(l, null);
		Test.stopTest();

		Assert.isTrue(result.isSuccess(), 'Lead conversion should succeed');

		Account acc = [
			SELECT BillingStreet, BillingCity, BillingState, BillingPostalCode, BillingCountry,
				BillingLatitude, BillingLongitude, Created_From_Lead_Conversion__c
			FROM Account
			WHERE Id = :result.getAccountId()
		];
		Assert.isTrue(acc.Created_From_Lead_Conversion__c, 'Flag should be set on new account');
		Assert.isNull(acc.BillingStreet, 'Billing street should be cleared on new account');
		Assert.isNull(acc.BillingCity);
		Assert.isNull(acc.BillingState);
		Assert.isNull(acc.BillingPostalCode);
		Assert.isNull(acc.BillingCountry);
		Assert.isNull(acc.BillingLatitude);
		Assert.isNull(acc.BillingLongitude);

		Opportunity opp = [
			SELECT Project_Street__c, Project_City__c, Project_State__c, Project_State_Code__c,
				Project_PostalCode__c, Project_Country__c
			FROM Opportunity
			WHERE Id = :result.getOpportunityId()
		];
		Assert.areEqual(LEAD_STREET, opp.Project_Street__c);
		Assert.areEqual(LEAD_CITY, opp.Project_City__c);
		Assert.areEqual(LEAD_STATE, opp.Project_State__c);
		Assert.areEqual('AZ', opp.Project_State_Code__c, 'State code should be copied from Lead.StateCode on conversion');
		Assert.areEqual(LEAD_POSTAL, opp.Project_PostalCode__c);
		Assert.areEqual(LEAD_COUNTRY, opp.Project_Country__c);
	}

	@IsTest
	static void nonConversionUpdate_doesNotChangeOpportunityOrAccount() {
		Lead l = buildLead('plain');
		insert l;

		Test.startTest();
		l.Priority__c = 'Medium';
		l.Discount__c = 10;
		l.Status = 'Working';
		update l;
		Test.stopTest();

		Assert.areEqual(0, [SELECT COUNT() FROM Opportunity]);
		Assert.areEqual(0, [SELECT COUNT() FROM Account]);
	}

	private static final String SEGMENT_RESIDENTIAL = 'Residential';
	private static final String SEGMENT_COMMERCIAL = 'Commercial (C&I)';

	private static Database.LeadConvertResult convertWithoutOpportunity(Lead l, Id existingAccountId) {
		Database.LeadConvert lc = new Database.LeadConvert();
		lc.setLeadId(l.Id);
		LeadStatus convertedStatus = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1];
		lc.setConvertedStatus(convertedStatus.MasterLabel);
		lc.setDoNotCreateOpportunity(true);
		if (existingAccountId != null) {
			lc.setAccountId(existingAccountId);
		}
		return Database.convertLead(lc);
	}

	private static Set<String> segmentsOf(Id accountId) {
		Account acc = [SELECT Market_Segment__c FROM Account WHERE Id = :accountId];
		return acc.Market_Segment__c == null
			? new Set<String>()
			: new Set<String>(acc.Market_Segment__c.split(';'));
	}

	@IsTest
	static void convert_newAccount_copiesMarketSegmentAndKeepsBillingReset() {
		Lead l = buildLead('segment-new');
		l.Market_Segment__c = SEGMENT_RESIDENTIAL;
		insert l;

		Test.startTest();
		Database.LeadConvertResult result = convert(l, null);
		Test.stopTest();

		Assert.areEqual(new Set<String>{ SEGMENT_RESIDENTIAL }, segmentsOf(result.getAccountId()),
			'New account should get the lead market segment');
		Account acc = [SELECT BillingStreet, Created_From_Lead_Conversion__c FROM Account WHERE Id = :result.getAccountId()];
		Assert.isTrue(acc.Created_From_Lead_Conversion__c, 'Billing reset should still run together with the segment update');
		Assert.isNull(acc.BillingStreet);
	}

	@IsTest
	static void convert_existingAccount_addsSegmentAndKeepsExistingOnes() {
		Account existing = new Account(Name = 'Existing Installer', Market_Segment__c = SEGMENT_COMMERCIAL);
		insert existing;
		Lead l = buildLead('segment-existing');
		l.Market_Segment__c = SEGMENT_RESIDENTIAL;
		insert l;

		Test.startTest();
		convert(l, existing.Id);
		Test.stopTest();

		Assert.areEqual(new Set<String>{ SEGMENT_COMMERCIAL, SEGMENT_RESIDENTIAL }, segmentsOf(existing.Id),
			'Lead segment should be added, existing segment kept');
	}

	@IsTest
	static void convert_existingAccountWithSameSegment_leavesSegmentUnchanged() {
		Account existing = new Account(Name = 'Existing Resi Installer', Market_Segment__c = SEGMENT_RESIDENTIAL);
		insert existing;
		Lead l = buildLead('segment-same');
		l.Market_Segment__c = SEGMENT_RESIDENTIAL;
		insert l;

		Test.startTest();
		convert(l, existing.Id);
		Test.stopTest();

		Assert.areEqual(new Set<String>{ SEGMENT_RESIDENTIAL }, segmentsOf(existing.Id),
			'Segment already on the account should not be duplicated');
	}

	@IsTest
	static void convert_leadWithoutSegment_doesNotChangeAccountSegment() {
		Account existing = new Account(Name = 'Existing Commercial Installer', Market_Segment__c = SEGMENT_COMMERCIAL);
		insert existing;
		Lead l = buildLead('segment-blank');
		insert l;

		Test.startTest();
		convert(l, existing.Id);
		Test.stopTest();

		Assert.areEqual(new Set<String>{ SEGMENT_COMMERCIAL }, segmentsOf(existing.Id),
			'Lead without segment should leave the account untouched');
	}

	@IsTest
	static void convert_withoutOpportunity_stillAddsSegment() {
		Account existing = new Account(Name = 'Existing No Opp Installer');
		insert existing;
		Lead l = buildLead('segment-no-opp');
		l.Market_Segment__c = SEGMENT_COMMERCIAL;
		insert l;

		Test.startTest();
		Database.LeadConvertResult result = convertWithoutOpportunity(l, existing.Id);
		Test.stopTest();

		Assert.isNull(result.getOpportunityId(), 'No opportunity should be created');
		Assert.areEqual(new Set<String>{ SEGMENT_COMMERCIAL }, segmentsOf(existing.Id),
			'Segment should be added even when no opportunity is created');
	}

	@IsTest
	static void convert_twoLeadsIntoSameAccount_addsBothSegments() {
		Account existing = new Account(Name = 'Existing Mixed Installer');
		insert existing;
		Lead resi = buildLead('segment-bulk-resi');
		resi.Market_Segment__c = SEGMENT_RESIDENTIAL;
		Lead commercial = buildLead('segment-bulk-com');
		commercial.Market_Segment__c = SEGMENT_COMMERCIAL;
		insert new List<Lead>{ resi, commercial };

		LeadStatus convertedStatus = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1];
		List<Database.LeadConvert> conversions = new List<Database.LeadConvert>();
		for (Lead l : new List<Lead>{ resi, commercial }) {
			Database.LeadConvert lc = new Database.LeadConvert();
			lc.setLeadId(l.Id);
			lc.setConvertedStatus(convertedStatus.MasterLabel);
			lc.setAccountId(existing.Id);
			conversions.add(lc);
		}

		Test.startTest();
		List<Database.LeadConvertResult> results = Database.convertLead(conversions);
		Test.stopTest();

		for (Database.LeadConvertResult r : results) {
			Assert.isTrue(r.isSuccess(), 'Bulk conversion should succeed');
		}
		Assert.areEqual(new Set<String>{ SEGMENT_RESIDENTIAL, SEGMENT_COMMERCIAL }, segmentsOf(existing.Id),
			'Both lead segments should end up on the shared account');
	}

	@IsTest
	static void addSegment_handlesBlankDuplicateAndNewValues() {
		Assert.areEqual(SEGMENT_RESIDENTIAL, LeadService.addSegment(null, SEGMENT_RESIDENTIAL));
		Assert.areEqual(SEGMENT_RESIDENTIAL, LeadService.addSegment(SEGMENT_RESIDENTIAL, SEGMENT_RESIDENTIAL));
		Assert.areEqual(SEGMENT_RESIDENTIAL, LeadService.addSegment(SEGMENT_RESIDENTIAL, null));
		Assert.areEqual(
			SEGMENT_COMMERCIAL + ';' + SEGMENT_RESIDENTIAL,
			LeadService.addSegment(SEGMENT_COMMERCIAL, SEGMENT_RESIDENTIAL)
		);
	}
}
