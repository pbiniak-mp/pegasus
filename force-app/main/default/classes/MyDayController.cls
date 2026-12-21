public with sharing class MyDayController {
	@AuraEnabled(Cacheable=true)
	public static MyDayService.MyDay getMyDay(Integer daysAhead) {
		try {
			return MyDayService.getMyDay(daysAhead);
		} catch (Exception e) {
			throw handledError(Constants.MY_DAY_LOAD_ERROR, e);
		}
	}

	@AuraEnabled
	public static void completeTask(Id taskId) {
		try {
			MyDayService.completeTask(taskId);
		} catch (Exception e) {
			throw handledError(Constants.MY_DAY_COMPLETE_ERROR, e);
		}
	}

	private static AuraHandledException handledError(
		String prefix,
		Exception cause
	) {
		String message = prefix + cause.getMessage();
		AuraHandledException error = new AuraHandledException(message);
		error.setMessage(message);
		return error;
	}
}
