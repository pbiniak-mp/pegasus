@IsTest
private class MyDayControllerTest {
	@TestSetup
	static void setup() {
		User teammate = new User(
			Alias = 'mydaytm',
			LastName = 'My Day Teammate',
			Email = 'my-day@example.invalid',
			Username = 'my-day.' +
				UserInfo.getOrganizationId() +
				'.' +
				Datetime.now().getTime() +
				'@example.invalid',
			CommunityNickname = 'myday' + Datetime.now().getTime(),
			ProfileId = UserInfo.getProfileId(),
			TimeZoneSidKey = 'America/Los_Angeles',
			LocaleSidKey = 'en_US',
			EmailEncodingKey = 'UTF-8',
			LanguageLocaleKey = 'en_US'
		);
		insert teammate;
		// Separate setup and business DML.
		System.runAs(new User(Id = UserInfo.getUserId())) {
			Account account = new Account(Name = 'My Day Account');
			insert account;
			Contact contact = new Contact(
				LastName = 'My Day Contact',
				AccountId = account.Id
			);
			insert contact;
			Date today = Date.today();
			insert new List<Task>{
				newTask(
					'Overdue call',
					account.Id,
					contact.Id,
					today.addDays(-2),
					'High',
					null
				),
				newTask('Today follow up', account.Id, null, today, 'Normal', null),
				newTask(
					'Upcoming check-in',
					account.Id,
					null,
					today.addDays(2),
					'Normal',
					null
				),
				newTask(
					'Beyond horizon',
					account.Id,
					null,
					today.addDays(20),
					'Normal',
					null
				),
				newTask('Closed task', account.Id, null, today, 'Normal', 'Completed'),
				newTask(
					'Teammate task',
					account.Id,
					null,
					today,
					'Normal',
					null,
					teammate.Id
				)
			};
			insert new List<Event>{
				newEvent(
					'Today meeting',
					account.Id,
					contact.Id,
					today,
					10,
					teammate.Id,
					false
				),
				newEvent(
					'Today meeting mine',
					account.Id,
					contact.Id,
					today,
					14,
					null,
					false
				),
				newEvent(
					'Tomorrow meeting',
					account.Id,
					null,
					today.addDays(1),
					9,
					null,
					false
				),
				newEvent(
					'Far meeting',
					account.Id,
					null,
					today.addDays(10),
					9,
					null,
					false
				),
				newEvent(
					'All day trial',
					account.Id,
					null,
					today.addDays(1),
					0,
					null,
					true
				)
			};
		}
	}

	@IsTest
	static void returnsOwnOpenTasksAndEventsInsideTheHorizon() {
		Test.startTest();
		MyDayService.MyDay day = MyDayController.getMyDay(3);
		Test.stopTest();

		Map<String, MyDayService.Item> bySubject = new Map<String, MyDayService.Item>();
		for (MyDayService.Item item : day.items) {
			bySubject.put(item.subject, item);
		}
		Assert.areEqual(Date.today(), day.today, 'Today is the running user date');
		Assert.areEqual(
			UserInfo.getFirstName(),
			day.firstName,
			'First name is returned'
		);
		Assert.areEqual(
			new Set<String>{
				'Overdue call',
				'Today follow up',
				'Upcoming check-in',
				'Today meeting mine',
				'Tomorrow meeting',
				'All day trial'
			},
			bySubject.keySet(),
			'Only own open tasks and events inside the horizon'
		);

		MyDayService.Item overdue = bySubject.get('Overdue call');
		Assert.areEqual(Constants.MY_DAY_KIND_TASK, overdue.kind, 'Task kind');
		Assert.areEqual(-2, overdue.dayOffset, 'Overdue offset');
		Assert.isTrue(overdue.highPriority, 'High priority flag');
		Assert.areEqual('My Day Account', overdue.accountName, 'Account name');
		Assert.areEqual('My Day Contact', overdue.whoName, 'Contact name');
		Assert.areEqual('Call', overdue.activityType, 'Task type');

		MyDayService.Item meeting = bySubject.get('Today meeting mine');
		Assert.areEqual(Constants.MY_DAY_KIND_EVENT, meeting.kind, 'Event kind');
		Assert.areEqual(0, meeting.dayOffset, 'Today offset');
		Assert.areEqual('Teams', meeting.location, 'Location');
		Assert.isNotNull(meeting.startTime, 'Start time');

		MyDayService.Item allDay = bySubject.get('All day trial');
		Assert.isTrue(allDay.allDay, 'All-day flag');
		Assert.areEqual(1, allDay.dayOffset, 'All-day event tomorrow');
	}

	@IsTest
	static void normalizesTheNumberOfDaysAhead() {
		Test.startTest();
		MyDayService.MyDay defaultDays = MyDayController.getMyDay(null);
		MyDayService.MyDay capped = MyDayController.getMyDay(100);
		Test.stopTest();

		Assert.isFalse(
			subjects(defaultDays).contains('Far meeting'),
			'Default horizon excludes day 10'
		);
		Assert.isTrue(
			subjects(capped).contains('Far meeting'),
			'Capped horizon still covers day 10'
		);
		Assert.isFalse(
			subjects(capped).contains('Beyond horizon'),
			'Day 20 is beyond the maximum horizon'
		);
	}

	@IsTest
	static void completesOwnOpenTask() {
		Task target = [SELECT Id FROM Task WHERE Subject = 'Today follow up'];

		Test.startTest();
		MyDayController.completeTask(target.Id);
		Test.stopTest();

		Assert.areEqual(
			Constants.TODO_STATUS_COMPLETED,
			[SELECT Status FROM Task WHERE Id = :target.Id].Status,
			'Task is completed'
		);
	}

	@IsTest
	static void rejectsTasksThatAreNotOpenOrNotOwn() {
		Task closed = [SELECT Id FROM Task WHERE Subject = 'Closed task'];
		Task teammate = [SELECT Id FROM Task WHERE Subject = 'Teammate task'];

		Test.startTest();
		for (Id taskId : new List<Id>{ closed.Id, teammate.Id, null }) {
			try {
				MyDayController.completeTask(taskId);
				Assert.fail('Expected an error for ' + taskId);
			} catch (AuraHandledException e) {
				Assert.isTrue(
					e.getMessage().startsWith(Constants.MY_DAY_COMPLETE_ERROR),
					'Prefixed message'
				);
			}
		}
		Test.stopTest();

		Assert.areEqual(
			Constants.TODO_STATUS_OPEN,
			[SELECT Status FROM Task WHERE Id = :teammate.Id].Status,
			'Teammate task stays open'
		);
	}

	private static Set<String> subjects(MyDayService.MyDay day) {
		Set<String> result = new Set<String>();
		for (MyDayService.Item item : day.items) {
			result.add(item.subject);
		}
		return result;
	}

	private static Task newTask(
		String subject,
		Id accountId,
		Id contactId,
		Date due,
		String priority,
		String status
	) {
		return newTask(subject, accountId, contactId, due, priority, status, null);
	}

	private static Task newTask(
		String subject,
		Id accountId,
		Id contactId,
		Date due,
		String priority,
		String status,
		Id ownerId
	) {
		Task t = new Task(
			Subject = subject,
			WhatId = accountId,
			WhoId = contactId,
			ActivityDate = due,
			Priority = priority,
			Status = status == null ? Constants.TODO_STATUS_OPEN : status,
			Task_Type__c = 'Call'
		);
		if (ownerId != null) {
			t.OwnerId = ownerId;
		}
		return t;
	}

	private static Event newEvent(
		String subject,
		Id accountId,
		Id contactId,
		Date day,
		Integer hour,
		Id ownerId,
		Boolean allDay
	) {
		Event e = new Event(
			Subject = subject,
			WhatId = accountId,
			WhoId = contactId,
			Location = 'Teams'
		);
		if (allDay) {
			e.IsAllDayEvent = true;
			e.ActivityDate = day;
			e.DurationInMinutes = 1440;
		} else {
			e.StartDateTime = Datetime.newInstance(
				day,
				Time.newInstance(hour, 0, 0, 0)
			);
			e.EndDateTime = e.StartDateTime.addHours(1);
		}
		if (ownerId != null) {
			e.OwnerId = ownerId;
		}
		return e;
	}
}
