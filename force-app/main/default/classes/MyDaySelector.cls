public inherited sharing class MyDaySelector {
	// Open tasks of one owner due up to the horizon, overdue included.
	public static List<Task> getOpenTasks(Id ownerId, Date lastDay) {
		return [
			SELECT
				Id,
				Subject,
				ActivityDate,
				Priority,
				Task_Type__c,
				AccountId,
				Account.Name,
				WhoId,
				Who.Name,
				WhatId,
				What.Name
			FROM Task
			WHERE
				OwnerId = :ownerId
				AND IsClosed = FALSE
				AND ActivityDate != NULL
				AND ActivityDate <= :lastDay
			WITH USER_MODE
			ORDER BY ActivityDate ASC, Priority ASC, Subject ASC
			LIMIT :Constants.MY_DAY_ROW_LIMIT
		];
	}

	// Timed events starting in [rangeStart, rangeEnd) and all-day events in [firstDay, lastDay].
	public static List<Event> getEvents(
		Id ownerId,
		Datetime rangeStart,
		Datetime rangeEnd,
		Date firstDay,
		Date lastDay
	) {
		return [
			SELECT
				Id,
				Subject,
				StartDateTime,
				EndDateTime,
				IsAllDayEvent,
				ActivityDate,
				Location,
				Event_Type__c,
				AccountId,
				Account.Name,
				WhoId,
				Who.Name,
				WhatId,
				What.Name
			FROM Event
			WHERE
				OwnerId = :ownerId
				AND ((IsAllDayEvent = FALSE
				AND StartDateTime >= :rangeStart
				AND StartDateTime < :rangeEnd)
				OR (IsAllDayEvent = TRUE
				AND ActivityDate >= :firstDay
				AND ActivityDate <= :lastDay))
			WITH USER_MODE
			ORDER BY StartDateTime ASC
			LIMIT :Constants.MY_DAY_ROW_LIMIT
		];
	}

	public static Task getOpenTaskOfOwner(Id taskId, Id ownerId) {
		List<Task> tasks = [
			SELECT Id
			FROM Task
			WHERE Id = :taskId AND OwnerId = :ownerId AND IsClosed = FALSE
			WITH USER_MODE
			LIMIT 1
		];
		return tasks.isEmpty() ? null : tasks[0];
	}
}
