export interface DemoUser {
	id: string;
	email: string;
	user_metadata: Record<string, unknown>;
}

const SESSION_KEY = 'allathome:demo-session';

/** Demo auth is local-only; demo sessions never create Supabase users or records. */
export function isDemoAuthAvailable(): boolean {
	return import.meta.env.DEV;
}

export async function signInDemo(email: string, password: string): Promise<DemoUser | null> {
	if (!import.meta.env.DEV) return null;
	const { demoAccounts, demoPassword } = await import('./demo-accounts');
	if (password !== demoPassword) return null;
	const account = demoAccounts[email.trim().toLowerCase()];
	if (!account) return null;
	storeDemoUser(account);
	return account;
}

export function createDemoUser(input: { email: string; fullName: string; role: string }): DemoUser {
	const user: DemoUser = {
		id: `demo-${crypto.randomUUID()}`,
		email: input.email.trim().toLowerCase(),
		user_metadata: {
			full_name: input.fullName.trim(),
			intended_role: input.role === 'provider' ? 'provider' : 'customer',
			onboarding_completed: false,
		},
	};
	storeDemoUser(user);
	return user;
}

export function getDemoUser(): DemoUser | null {
	if (!isDemoAuthAvailable()) return null;
	try {
		const value = sessionStorage.getItem(SESSION_KEY);
		if (!value) return null;
		const parsed = JSON.parse(value) as DemoUser;
		return typeof parsed?.email === 'string' && parsed.user_metadata ? parsed : null;
	} catch {
		return null;
	}
}

export function updateDemoUserMetadata(metadata: Record<string, unknown>): DemoUser | null {
	const user = getDemoUser();
	if (!user) return null;
	const updated = { ...user, user_metadata: { ...user.user_metadata, ...metadata } };
	storeDemoUser(updated);
	return updated;
}

export function signOutDemo(): void {
	if (isDemoAuthAvailable()) sessionStorage.removeItem(SESSION_KEY);
}

function storeDemoUser(user: DemoUser): void {
	if (isDemoAuthAvailable()) sessionStorage.setItem(SESSION_KEY, JSON.stringify(user));
}
