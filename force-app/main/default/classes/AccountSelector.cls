public inherited sharing class AccountSelector {

	public static List<Account> getAccountsByIds(Set<Id> ids) {
		return [
			SELECT
				Id,
				CreatedDate,
				BillingStreet,
				BillingCity,
				BillingState,
				BillingPostalCode,
				BillingCountry,
				BillingLatitude,
				BillingLongitude,
				Created_From_Lead_Conversion__c,
				Market_Segment__c
			FROM Account
			WHERE Id IN :ids
		];
	}

	public static List<Account> getNamingAcronymsByIds(Set<Id> ids) {
		return [
			SELECT Id, Naming_Acronym__c
			FROM Account
			WHERE Id IN :ids
		];
	}
}
