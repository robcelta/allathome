export type DemoRequestStatus = 'pending' | 'accepted' | 'rejected';

export interface DemoServiceRequest {
	id: string;
	customer_id: string;
	customer_name: string;
	provider_user_id: string;
	provider_listing_id: string;
	provider_name: string;
	service: string;
	description: string;
	city: string;
	country: string;
	address: string;
	desired_date: string;
	desired_time: string;
	status: DemoRequestStatus;
	created_at: string;
}

const STORAGE_KEY = 'allathome:demo-requests';

function readRequests(): DemoServiceRequest[] {
	try {
		const value = sessionStorage.getItem(STORAGE_KEY);
		return value ? JSON.parse(value) as DemoServiceRequest[] : [];
	} catch {
		return [];
	}
}

function writeRequests(requests: DemoServiceRequest[]) {
	sessionStorage.setItem(STORAGE_KEY, JSON.stringify(requests));
}

export function createDemoRequest(input: Omit<DemoServiceRequest, 'id' | 'status' | 'created_at'>): DemoServiceRequest {
	if (!import.meta.env.DEV) throw new Error('Demo requests are disabled outside local development.');
	const request: DemoServiceRequest = {
		...input,
		id: `DEMO-${crypto.randomUUID().slice(0, 8).toUpperCase()}`,
		status: 'pending',
		created_at: new Date().toISOString(),
	};
	writeRequests([...readRequests(), request]);
	return request;
}

export function getDemoRequestsForCustomer(customerId: string): DemoServiceRequest[] {
	return import.meta.env.DEV ? readRequests().filter((request) => request.customer_id === customerId) : [];
}

export function getDemoRequestsForProvider(providerUserId: string): DemoServiceRequest[] {
	return import.meta.env.DEV ? readRequests().filter((request) => request.provider_user_id === providerUserId) : [];
}

export function updateDemoRequestStatus(
	requestId: string,
	providerUserId: string,
	status: Extract<DemoRequestStatus, 'accepted' | 'rejected'>,
): boolean {
	if (!import.meta.env.DEV) return false;
	const requests = readRequests();
	const request = requests.find((item) => item.id === requestId && item.provider_user_id === providerUserId);
	if (!request || request.status !== 'pending') return false;
	request.status = status;
	writeRequests(requests);
	return true;
}
