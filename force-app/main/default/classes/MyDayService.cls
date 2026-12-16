public inherited sharing class MyDayService {
	public class MyDay {
		@AuraEnabled
		public String firstName;
		@AuraEnabled
		public Date today;
		@AuraEnabled
		public List<Item> items = new List<Item>();
	}

	public class Item {
		@AuraEnabled
		public Id id;
		@AuraEnabled
		public String kind;
		@AuraEnabled
		public String subject;
		@AuraEnabled
		public String activityType;
		// 0 = today, 1 = tomorrow, negative = overdue (tasks only)
		@AuraEnabled
		public Integer dayOffset;
		@AuraEnabled
		public Date day;
		@AuraEnabled
		public Datetime startTime;
		@AuraEnabled
		public Datetime endTime;
		@AuraEnabled
		public Boolean allDay = false;
		@AuraEnabled
		public Boolean highPriority = false;
		@AuraEnabled
		public String location;
		@AuraEnabled
		public Id accountId;
		@AuraEnabled
		public String accountName;
		@AuraEnabled
		public Id whoId;
		@AuraEnabled
		public String whoName;
	}

	public static MyDay getMyDay(Integer daysAhead) {
		Integer horizon = normalizeDays(daysAhead);
		Id ownerId = UserInfo.getUserId();
		// Date.today() and Datetime.newInstance use the running user's time zone.
		Date today = Date.today();
		Date lastDay = today.addDays(horizon);
		Datetime rangeStart = Datetime.newInstance(
			today,
			Time.newInstance(0, 0, 0, 0)
		);
		Datetime rangeEnd = Datetime.newInstance(
			lastDay.addDays(1),
			Time.newInstance(0, 0, 0, 0)
		);

		MyDay result = new MyDay();
		result.firstName = UserInfo.getFirstName();
		result.today = today;
		for (
			Event e : MyDaySelector.getEvents(
				ownerId,
				rangeStart,
				rangeEnd,
				today,
				lastDay
			)
		) {
			result.items.add(toItem(e, today));
		}
		for (Task t : MyDaySelector.getOpenTasks(ownerId, lastDay)) {
			result.items.add(toItem(t, today));
		}
		return result;
	}

	public static void completeTask(Id taskId) {
		Task source = taskId == null
			? null
			: MyDaySelector.getOpenTaskOfOwner(taskId, UserInfo.getUserId());
		if (source == null) {
			throw new IllegalArgumentException(Constants.MY_DAY_TASK_UNAVAILABLE);
		}
		// Update only Status so unrelated fields do not need edit access.
		Database.update(
			new Task(Id = source.Id, Status = Constants.TODO_STATUS_COMPLETED),
			AccessLevel.USER_MODE
		);
	}

	private static Integer normalizeDays(Integer daysAhead) {
		if (daysAhead == null || daysAhead < 0) {
			return Constants.MY_DAY_DEFAULT_DAYS_AHEAD;
		}
		return Math.min(daysAhead, Constants.MY_DAY_MAX_DAYS_AHEAD);
	}

	private static Item toItem(Event e, Date today) {
		Item item = baseItem(e.Id, Constants.MY_DAY_KIND_EVENT, e.Subject);
		item.activityType = e.Event_Type__c;
		item.allDay = e.IsAllDayEvent == true;
		item.day = item.allDay ? e.ActivityDate : e.StartDateTime.date();
		item.dayOffset = today.daysBetween(item.day);
		item.startTime = e.StartDateTime;
		item.endTime = e.EndDateTime;
		item.location = e.Location;
		setRelations(
			item,
			e.AccountId,
			e.Account?.Name,
			e.WhoId,
			e.Who?.Name,
			e.WhatId,
			e.What?.Name
		);
		return item;
	}

	private static Item toItem(Task t, Date today) {
		Item item = baseItem(t.Id, Constants.MY_DAY_KIND_TASK, t.Subject);
		item.activityType = t.Task_Type__c;
		item.day = t.ActivityDate;
		item.dayOffset = today.daysBetween(t.ActivityDate);
		item.highPriority = t.Priority == Constants.MY_DAY_PRIORITY_HIGH;
		setRelations(
			item,
			t.AccountId,
			t.Account?.Name,
			t.WhoId,
			t.Who?.Name,
			t.WhatId,
			t.What?.Name
		);
		return item;
	}

	private static Item baseItem(Id recordId, String kind, String subject) {
		Item item = new Item();
		item.id = recordId;
		item.kind = kind;
		item.subject = String.isBlank(subject) ? '(No subject)' : subject;
		return item;
	}

	// Prefer the derived Account; fall back to the related record (e.g. an Opportunity).
	private static void setRelations(
		Item item,
		Id accountId,
		String accountName,
		Id whoId,
		String whoName,
		Id whatId,
		String whatName
	) {
		item.accountId = accountId != null ? accountId : whatId;
		item.accountName = accountId != null ? accountName : whatName;
		item.whoId = whoId;
		item.whoName = whoName;
	}
}
