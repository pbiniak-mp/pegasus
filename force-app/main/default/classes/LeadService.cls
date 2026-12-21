public with sharing class LeadService {

	private static final String CLASS_NAME = 'LeadService';
	private static final String ERR_HANDLE_CONVERTED = 'Failed to process converted Leads';
	private static final String MULTI_SELECT_SEPARATOR = ';';

	public static void handleConvertedLeads(List<Lead> newList, Map<Id, Lead> oldMap) {
		if (newList == null || newList.isEmpty() || oldMap == null) return;

		List<Lead> justConverted = new List<Lead>();
		for (Lead l : newList) {
			Lead oldLead = oldMap.get(l.Id);
			if (oldLead == null) continue;
			if (l.IsConverted && !oldLead.IsConverted) {
				justConverted.add(l);
			}
		}

		if (justConverted.isEmpty()) return;

		try {
			processConversions(justConverted);
		} catch (Exception e) {
			BoltErrorLogger.logError(
				CLASS_NAME,
				'handleConvertedLeads',
				ERR_HANDLE_CONVERTED + ': ' + e.getMessage(),
				e.getStackTraceString(),
				Constants.SOURCE_TYPE_APEX,
				Constants.SEVERITY_ERROR,
				UserInfo.getUserId(),
				null
			);
			throw e;
		}
	}

	// For every converted Lead:
	// - with an Opportunity: copy the Lead address to the Opportunity project address and,
	//   when the Account was created by this conversion, clear its billing address;
	// - with a Market Segment: add it to Account.Market_Segment__c (multi-select),
	//   keeping the segments the Account already has.
	// Updates to the same Account are merged so each Account is updated once.
	private static void processConversions(List<Lead> justConverted) {
		Set<Id> accountIds = new Set<Id>();
		for (Lead l : justConverted) {
			if (l.ConvertedAccountId != null) accountIds.add(l.ConvertedAccountId);
		}

		Map<Id, Account> accountsById = accountIds.isEmpty()
			? new Map<Id, Account>()
			: new Map<Id, Account>(AccountSelector.getAccountsByIds(accountIds));

		List<Opportunity> opportunityUpdates = new List<Opportunity>();
		Map<Id, Account> accountUpdates = new Map<Id, Account>();

		for (Lead l : justConverted) {
			Account convertedAccount = l.ConvertedAccountId == null ? null : accountsById.get(l.ConvertedAccountId);

			if (l.ConvertedOpportunityId != null) {
				opportunityUpdates.add(buildOpportunityAddressUpdate(l));
				if (convertedAccount != null && isNewlyCreatedAccount(convertedAccount)) {
					applyNewConversionReset(getAccountUpdate(accountUpdates, convertedAccount.Id));
				}
			}

			if (convertedAccount != null && String.isNotBlank(l.Market_Segment__c)) {
				Account accountUpdate = accountUpdates.get(convertedAccount.Id);
				String currentSegments = accountUpdate != null && accountUpdate.Market_Segment__c != null
					? accountUpdate.Market_Segment__c
					: convertedAccount.Market_Segment__c;
				String mergedSegments = addSegment(currentSegments, l.Market_Segment__c);
				if (mergedSegments != currentSegments) {
					getAccountUpdate(accountUpdates, convertedAccount.Id).Market_Segment__c = mergedSegments;
				}
			}
		}

		if (!accountUpdates.isEmpty()) {
			update accountUpdates.values();
		}
		if (!opportunityUpdates.isEmpty()) {
			update opportunityUpdates;
		}
	}

	private static Account getAccountUpdate(Map<Id, Account> accountUpdates, Id accountId) {
		Account accountUpdate = accountUpdates.get(accountId);
		if (accountUpdate == null) {
			accountUpdate = new Account(Id = accountId);
			accountUpdates.put(accountId, accountUpdate);
		}
		return accountUpdate;
	}

	// Returns the multi-select value with the segment added, or the unchanged value
	// when the segment is already selected.
	@TestVisible
	private static String addSegment(String currentSegments, String segment) {
		if (String.isBlank(segment)) return currentSegments;
		if (String.isBlank(currentSegments)) return segment;
		List<String> selected = currentSegments.split(MULTI_SELECT_SEPARATOR);
		if (selected.contains(segment)) return currentSegments;
		selected.add(segment);
		return String.join(selected, MULTI_SELECT_SEPARATOR);
	}

	private static Opportunity buildOpportunityAddressUpdate(Lead l) {
		return new Opportunity(
			Id = l.ConvertedOpportunityId,
			Project_Street__c = l.Street,
			Project_City__c = l.City,
			Project_State__c = l.State,
			Project_State_Code__c = String.isNotBlank(l.StateCode) ? l.StateCode : StateCodeService.getCode(l.State),
			Project_PostalCode__c = l.PostalCode,
			Project_Country__c = l.Country
		);
	}

	private static void applyNewConversionReset(Account accountUpdate) {
		accountUpdate.Created_From_Lead_Conversion__c = true;
		accountUpdate.BillingStreet = null;
		accountUpdate.BillingCity = null;
		accountUpdate.BillingState = null;
		accountUpdate.BillingPostalCode = null;
		accountUpdate.BillingCountry = null;
		accountUpdate.BillingLatitude = null;
		accountUpdate.BillingLongitude = null;
	}

	// Account is "newly created during this Lead conversion" if its CreatedDate
	// is within the configured window of now(). Lead conversion creates the
	// Account immediately before the Lead.afterUpdate trigger fires in the same
	// transaction, so the gap is milliseconds; the window absorbs any skew.
	// Lead.ConvertedDate isn't used because it is Date-typed, not Datetime.
	private static Boolean isNewlyCreatedAccount(Account a) {
		if (a == null || a.CreatedDate == null) return false;
		Long createdMs = a.CreatedDate.getTime();
		Long nowMs = Datetime.now().getTime();
		Long windowMs = (Long) Constants.LEAD_CONVERSION_NEW_ACCOUNT_WINDOW_SECONDS * 1000L;
		return nowMs - createdMs <= windowMs;
	}
}
