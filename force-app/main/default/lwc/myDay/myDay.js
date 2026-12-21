import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getMyDay from '@salesforce/apex/MyDayController.getMyDay';
import completeTask from '@salesforce/apex/MyDayController.completeTask';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';

const KIND_EVENT = 'event';
const KIND_TASK = 'task';
const NOW_TICK_MS = 60000;
const COMING_UP_PREVIEW = 6;

const TYPE_ICONS = {
	Call: 'utility:call',
	'First Call': 'utility:call',
	'Text Message': 'utility:sms',
	'Web Meeting': 'utility:video',
	'First Meeting': 'utility:groups',
	'In-Person Meeting': 'utility:groups',
	'Other Meeting': 'utility:groups',
	'Joint Sales Call': 'utility:groups',
	'Prospecting Visit': 'utility:location',
	'Drop-In': 'utility:location',
	Training: 'utility:education',
	Trial: 'utility:light_bulb',
	'Distributor Event': 'utility:event',
	Networking: 'utility:people',
	Meal: 'utility:food_and_drink'
};

const timeFormat = new Intl.DateTimeFormat(LOCALE, {
	hour: 'numeric',
	minute: '2-digit',
	timeZone: TIME_ZONE
});
const hourFormat = new Intl.DateTimeFormat('en-US', {
	hour: 'numeric',
	hourCycle: 'h23',
	timeZone: TIME_ZONE
});
// Apex Dates arrive as yyyy-mm-dd: format them in UTC so they never shift a day.
const longDayFormat = new Intl.DateTimeFormat(LOCALE, {
	weekday: 'long',
	month: 'long',
	day: 'numeric',
	timeZone: 'UTC'
});
const shortDayFormat = new Intl.DateTimeFormat(LOCALE, {
	weekday: 'short',
	month: 'short',
	day: 'numeric',
	timeZone: 'UTC'
});

function parseDay(value) {
	const [year, month, day] = value.split('-').map(Number);
	return new Date(Date.UTC(year, month - 1, day));
}

function plural(count, word) {
	return `${count} ${word}${count === 1 ? '' : 's'}`;
}

export default class MyDay extends NavigationMixin(LightningElement) {
	@api daysAhead = 3;

	data;
	error;
	isLoading = true;
	showAllComingUp = false;
	completing = new Set();
	now = Date.now();

	wiredResult;
	timer;

	@wire(getMyDay, { daysAhead: '$daysAhead' })
	wiredDay(result) {
		this.wiredResult = result;
		const { data, error } = result;
		if (data) {
			this.data = data;
			this.error = undefined;
			this.isLoading = false;
		} else if (error) {
			this.error = error.body?.message || 'Unable to load your day.';
			this.isLoading = false;
		}
	}

	connectedCallback() {
		// Keeps the now marker and past meetings current without a reload.
		// eslint-disable-next-line @lwc/lwc/no-async-operation
		this.timer = setInterval(() => {
			this.now = Date.now();
		}, NOW_TICK_MS);
	}

	disconnectedCallback() {
		clearInterval(this.timer);
	}

	// ---------- header ----------

	get greeting() {
		const hour = Number(hourFormat.format(new Date(this.now)));
		const part =
			hour < 12
				? 'Good morning'
				: hour < 18
					? 'Good afternoon'
					: 'Good evening';
		return this.data?.firstName ? `${part}, ${this.data.firstName}` : part;
	}

	get todayLabel() {
		return this.data?.today
			? longDayFormat.format(parseDay(this.data.today))
			: '';
	}

	get summary() {
		const chips = [
			{
				key: 'meetings',
				label: plural(this.schedule.length, 'meeting'),
				className: 'day__chip'
			},
			{
				key: 'todos',
				label: `${this.todayTasks.length} to do`,
				className: 'day__chip'
			}
		];
		if (this.overdueTasks.length) {
			chips.push({
				key: 'overdue',
				label: `${this.overdueTasks.length} overdue`,
				className: 'day__chip day__chip_alert'
			});
		}
		return chips;
	}

	// ---------- sections ----------

	get items() {
		return this.data?.items || [];
	}

	get schedule() {
		return this.items
			.filter((item) => item.kind === KIND_EVENT && item.dayOffset === 0)
			.sort(
				(a, b) =>
					Number(b.allDay) - Number(a.allDay) ||
					this.toMs(a.startTime) - this.toMs(b.startTime)
			)
			.map((item) => this.decorateEvent(item));
	}

	get overdueTasks() {
		return this.items
			.filter((item) => item.kind === KIND_TASK && item.dayOffset < 0)
			.map((item) => this.decorateTask(item));
	}

	get todayTasks() {
		return this.items
			.filter((item) => item.kind === KIND_TASK && item.dayOffset === 0)
			.sort((a, b) => Number(b.highPriority) - Number(a.highPriority))
			.map((item) => this.decorateTask(item));
	}

	get comingUpAll() {
		const upcoming = this.items
			.filter((item) => item.dayOffset > 0)
			.sort(
				(a, b) =>
					a.dayOffset - b.dayOffset ||
					Number(b.kind === KIND_EVENT) -
						Number(a.kind === KIND_EVENT) ||
					this.toMs(a.startTime) - this.toMs(b.startTime)
			);
		return upcoming.map((item) => ({
			...this.base(item),
			when:
				item.kind === KIND_EVENT
					? item.allDay
						? 'All day'
						: this.formatTime(item.startTime)
					: 'To do',
			dayLabel:
				item.dayOffset === 1
					? 'Tomorrow'
					: shortDayFormat.format(parseDay(item.day))
		}));
	}

	get comingUpGroups() {
		const visible = this.showAllComingUp
			? this.comingUpAll
			: this.comingUpAll.slice(0, COMING_UP_PREVIEW);
		const groups = [];
		visible.forEach((item) => {
			let group = groups[groups.length - 1];
			if (!group || group.label !== item.dayLabel) {
				group = { label: item.dayLabel, items: [] };
				groups.push(group);
			}
			group.items.push(item);
		});
		return groups;
	}

	get hasSchedule() {
		return this.schedule.length > 0;
	}

	get hasOverdue() {
		return this.overdueTasks.length > 0;
	}

	get hasTodayTasks() {
		return this.todayTasks.length > 0;
	}

	get hasNoTasks() {
		return !this.hasOverdue && !this.hasTodayTasks;
	}

	get hasComingUp() {
		return this.comingUpAll.length > 0;
	}

	get showComingUpToggle() {
		return this.comingUpAll.length > COMING_UP_PREVIEW;
	}

	get comingUpToggleLabel() {
		return this.showAllComingUp
			? 'Show less'
			: `Show all ${this.comingUpAll.length}`;
	}

	get showSpinner() {
		return this.isLoading && !this.data;
	}

	// ---------- decorators ----------

	base(item) {
		const context = [item.accountName, item.whoName]
			.filter(Boolean)
			.join(' · ');
		return {
			...item,
			key: item.id,
			context,
			icon:
				TYPE_ICONS[item.activityType] ||
				(item.kind === KIND_EVENT ? 'utility:event' : 'utility:task')
		};
	}

	decorateEvent(item) {
		const start = this.toMs(item.startTime);
		const end = this.toMs(item.endTime) || start;
		const isNow = !item.allDay && start <= this.now && this.now < end;
		const isPast = !item.allDay && end <= this.now;
		let className = 'day__event';
		if (isNow) className += ' day__event_now';
		if (isPast) className += ' day__event_past';
		return {
			...this.base(item),
			isNow,
			className,
			startLabel: item.allDay
				? 'All day'
				: this.formatTime(item.startTime),
			endLabel: item.allDay ? '' : this.formatTime(item.endTime)
		};
	}

	decorateTask(item) {
		const isCompleting = this.completing.has(item.id);
		const days = -item.dayOffset;
		let dueLabel = '';
		if (item.dayOffset < 0) {
			dueLabel = days === 1 ? 'Yesterday' : `${days} days overdue`;
		}
		return {
			...this.base(item),
			dueLabel,
			isCompleting,
			className: isCompleting ? 'day__task day__task_done' : 'day__task',
			checkLabel: `Complete ${item.subject}`
		};
	}

	toMs(value) {
		return value ? new Date(value).getTime() : 0;
	}

	formatTime(value) {
		return value ? timeFormat.format(new Date(value)) : '';
	}

	// ---------- actions ----------

	async handleComplete(event) {
		const taskId = event.currentTarget.dataset.id;
		if (!taskId || this.completing.has(taskId)) return;
		this.completing = new Set(this.completing).add(taskId);
		try {
			await completeTask({ taskId });
			await refreshApex(this.wiredResult);
		} catch (error) {
			this.dispatchEvent(
				new ShowToastEvent({
					title: 'Task not completed',
					message:
						error.body?.message || 'Please refresh and try again.',
					variant: 'error'
				})
			);
		} finally {
			const next = new Set(this.completing);
			next.delete(taskId);
			this.completing = next;
		}
	}

	async handleRefresh() {
		this.isLoading = true;
		this.now = Date.now();
		try {
			await refreshApex(this.wiredResult);
		} finally {
			this.isLoading = false;
		}
	}

	handleToggleComingUp() {
		this.showAllComingUp = !this.showAllComingUp;
	}

	handleOpen(event) {
		event.preventDefault();
		const recordId = event.currentTarget.dataset.id;
		if (!recordId) return;
		this[NavigationMixin.Navigate]({
			type: 'standard__recordPage',
			attributes: { recordId, actionName: 'view' }
		});
	}

	handleOpenCalendar() {
		this[NavigationMixin.Navigate]({
			type: 'standard__objectPage',
			attributes: { objectApiName: 'Event', actionName: 'home' }
		});
	}

	handleOpenTasks() {
		this[NavigationMixin.Navigate]({
			type: 'standard__objectPage',
			attributes: { objectApiName: 'Task', actionName: 'home' }
		});
	}
}
