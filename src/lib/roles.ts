export type AppMode = 'customer' | 'provider';

const MODE_KEY = 'allathome:active-mode';

export const modeLabels: Record<AppMode, string> = {
	customer: 'Espacio de cliente',
	provider: 'Espacio profesional',
};

/**
 * One account, two spaces. Everyone can act as a customer; accounts whose
 * profile role is "provider" can also switch to the provider space.
 * The active space is a UI preference only, never an authorization source.
 */
export function getAvailableModes(baseRole: AppMode): AppMode[] {
	return baseRole === 'provider' ? ['customer', 'provider'] : ['customer'];
}

export function resolveActiveMode(baseRole: AppMode): AppMode {
	try {
		const stored = localStorage.getItem(MODE_KEY);
		if ((stored === 'customer' || stored === 'provider') && getAvailableModes(baseRole).includes(stored)) return stored;
	} catch {
		// storage unavailable: fall through to the account default
	}
	return baseRole;
}

export function setActiveMode(mode: AppMode): void {
	try {
		localStorage.setItem(MODE_KEY, mode);
	} catch {
		// ignore
	}
}

/**
 * Renders the switch into every [data-mode-switch] container.
 * Provider accounts get a two-way toggle; customer accounts get a
 * "Quiero ofrecer servicios" link that opens onboarding as provider.
 */
export function initModeSwitch(baseRole: AppMode, activeMode: AppMode): void {
	for (const element of document.querySelectorAll<HTMLElement>('[data-provider-only]')) {
		element.hidden = !(baseRole === 'provider' && activeMode === 'provider');
	}
	for (const container of document.querySelectorAll<HTMLElement>('[data-mode-switch]')) {
		container.replaceChildren();
		if (baseRole === 'provider') {
			container.setAttribute('role', 'group');
			container.setAttribute('aria-label', 'Cambiar de espacio');
			for (const mode of getAvailableModes(baseRole)) {
				const button = document.createElement('button');
				button.type = 'button';
				button.className = 'mode-switch__option';
				button.textContent = mode === 'customer' ? 'Cliente' : 'Profesional';
				button.setAttribute('aria-pressed', String(mode === activeMode));
				if (mode === activeMode) button.classList.add('mode-switch__option--active');
				button.addEventListener('click', () => {
					if (mode === activeMode) return;
					setActiveMode(mode);
					// Reload so each page re-renders with the new space.
					window.location.reload();
				});
				container.append(button);
			}
		} else {
			const link = document.createElement('a');
			link.className = 'mode-switch__cta';
			link.href = '/app/onboarding/?role=provider';
			link.textContent = 'Quiero ofrecer servicios';
			container.append(link);
		}
		container.hidden = false;
	}
}
