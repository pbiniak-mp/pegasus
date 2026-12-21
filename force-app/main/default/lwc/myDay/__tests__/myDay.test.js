import { createElement } from 'lwc';
import MyDay from 'c/myDay';
import getMyDay from '@salesforce/apex/MyDayController.getMyDay';
import completeTask from '@salesforce/apex/MyDayController.completeTask';

jest.mock(
	'@salesforce/apex/MyDayController.getMyDay',
	() => {
		const {
			createApexTestWireAdapter
		} = require('@salesforce/sfdx-lwc-jest');
		return { default: createApexTestWireAdapter(jest.fn()) };
	},
	{ virtual: true }
);

jest.mock(
	'@salesforce/apex/MyDayController.completeTask',
	() => ({ default: jest.fn() }),
	{ virtual: true }
);

const hoursFromNow = (hours) =>
	new Date(Date.now() + hours * 3600000).toISOString();

const DAY = {
	firstName: 'Agathe',
	today: '2026-12-07',
	items: [
		{
			id: '00U000000000001',
			kind: 'event',
			subject: 'Earlier meeting',
			activityType: 'Web Meeting',
			dayOffset: 0,
			day: '2026-12-07',
			startTime: hoursFromNow(-3),
			endTime: hoursFromNow(-2),
			allDay: false,
			accountId: '001000000000001',
			accountName: 'Cherry Street Energy'
		},
		{
			id: '00U000000000002',
			kind: 'event',
			subject: 'Current meeting',
			activityType: 'Drop-In',
			dayOffset: 0,
			day: '2026-12-07',
			startTime: hoursFromNow(-0.5),
			endTime: hoursFromNow(0.5),
			allDay: false,
			location: 'Vacaville, CA',
			accountId: '001000000000002',
			accountName: 'Citadel'
		},
		{
			id: '00T000000000001',
			kind: 'task',
			subject: 'Overdue call',
			activityType: 'Call',
			dayOffset: -3,
			day: '2026-12-04',
			highPriority: true,
			accountId: '001000000000003',
			accountName: 'Sunrise Solar IL'
		},
		{
			id: '00T000000000002',
			kind: 'task',
			subject: 'Today text',
			activityType: 'Text Message',
			dayOffset: 0,
			day: '2026-12-07',
			accountId: '001000000000004',
			accountName: 'Go Local Energy',
			whoName: 'Ryno Irwin'
		},
		{
			id: '00U000000000003',
			kind: 'event',
			subject: 'Tomorrow meeting',
			activityType: 'First Meeting',
			dayOffset: 1,
			day: '2026-12-08',
			startTime: hoursFromNow(24),
			endTime: hoursFromNow(25),
			allDay: false,
			accountName: 'Go Local Energy'
		}
	]
};

const flush = () => Promise.resolve();

describe('c-my-day', () => {
	afterEach(() => {
		while (document.body.firstChild) {
			document.body.removeChild(document.body.firstChild);
		}
		jest.clearAllMocks();
	});

	function render() {
		const element = createElement('c-my-day', { is: MyDay });
		document.body.appendChild(element);
		getMyDay.emit(DAY);
		return flush().then(() => element);
	}

	it('renders greeting, summary, schedule, tasks and coming up', async () => {
		const element = await render();
		const root = element.shadowRoot;
		expect(root.querySelector('.day__greeting').textContent).toContain(
			'Agathe'
		);
		const chips = [...root.querySelectorAll('.day__chip')].map(
			(c) => c.textContent
		);
		expect(chips).toEqual(['2 meetings', '1 to do', '1 overdue']);
		expect(root.querySelectorAll('.day__event')).toHaveLength(2);
		expect(
			root.querySelector('.day__event_past .day__title').textContent
		).toBe('Earlier meeting');
		expect(
			root.querySelector('.day__event_now .day__title').textContent
		).toBe('Current meeting');
		expect(root.querySelector('.day__now')).not.toBeNull();
		expect(root.querySelector('.day__due').textContent).toBe(
			'3 days overdue'
		);
		expect(root.querySelectorAll('.day__task')).toHaveLength(2);
		expect(root.querySelector('.day__coming .day__group').textContent).toBe(
			'Tomorrow'
		);
	});

	it('completes a task and refreshes', async () => {
		completeTask.mockResolvedValue();
		const element = await render();
		const check = element.shadowRoot.querySelector(
			'.day__check[data-id="00T000000000002"]'
		);
		check.click();
		await flush();
		expect(completeTask).toHaveBeenCalledWith({
			taskId: '00T000000000002'
		});
	});

	it('shows the error message', async () => {
		const element = createElement('c-my-day', { is: MyDay });
		document.body.appendChild(element);
		getMyDay.error({ message: 'Boom' });
		await flush();
		expect(element.shadowRoot.querySelector('.day__error')).not.toBeNull();
	});
});
