export const unitLabels: Record<string, string> = { fixed: 'por servicio', m2: 'por m²', hour: 'por hora', meter: 'por metro', km: 'por km' };

export function formatPrice(price: number, currency: string, unit?: string): string {
	const amount = new Intl.NumberFormat('es-AR', { maximumFractionDigits: 2 }).format(price);
	return `${currency} ${amount}${unit ? ` ${unitLabels[unit] ?? ''}`.trimEnd() : ''}`;
}

export const requestStatusLabels: Record<string, string> = {
	pending: 'Pendiente',
	accepted: 'Aceptada',
	rejected: 'Rechazada',
	completed: 'Completada',
	cancelled_by_customer: 'Cancelada por el cliente',
	cancelled_by_provider: 'Cancelada por el profesional',
	provider_no_show: 'El profesional no se presentó',
};

/** Representative start time for each time slot, used to compute the cancellation window. */
export const slotHours: Record<string, string> = { Mañana: '09:00', Tarde: '15:00', Noche: '20:00' };

/** Maps Postgres error messages raised by our triggers/RPCs to friendly Spanish text. */
export function friendlyDbError(message: string | undefined): string {
	const text = message ?? '';
	if (text.includes('contact_info_blocked')) return 'No puedes compartir correos, teléfonos, enlaces ni redes sociales en el chat.';
	if (text.includes('identity_document_required')) return 'Necesitamos tu documento de identidad para enviar la solicitud. Adjúntalo e inténtalo de nuevo.';
	if (text.includes('scheduled_in_past')) return 'Elige una fecha y un horario futuros.';
	if (text.includes('service_not_offered')) return 'Este profesional ya no ofrece ese servicio.';
	if (text.includes('provider_not_available')) return 'Este profesional no está disponible en este momento.';
	if (text.includes('request_not_cancellable')) return 'Esta solicitud ya no se puede cancelar.';
	if (text.includes('request_not_completable')) return 'Solo puedes completar un servicio aceptado cuya hora ya pasó.';
	if (text.includes('request_not_reportable')) return 'Puedes reportar la ausencia una hora después del horario acordado.';
	if (text.includes('request_not_reviewable') || text.includes('duplicate key')) return 'Solo puedes reseñar una vez cada servicio completado.';
	return 'No pudimos completar la acción. Inténtalo de nuevo.';
}

/** Maps Supabase Auth errors (English) to friendly Spanish text. */
export function friendlyAuthError(message: string | undefined, fallback = 'No pudimos completar la solicitud. Inténtalo de nuevo.'): string {
	const text = (message ?? '').toLowerCase();
	if (text.includes('invalid login credentials')) return 'El correo o la contraseña no son correctos.';
	if (text.includes('email not confirmed')) return 'Aún no confirmaste tu correo. Revisa tu bandeja de entrada y el spam.';
	if (text.includes('already registered') || text.includes('already been registered')) return 'Ya existe una cuenta con este correo. Prueba ingresar.';
	if (text.includes('password should be at least') || text.includes('weak password')) return 'La contraseña es muy débil. Usa al menos 8 caracteres, mejor si mezclas letras y números.';
	if (text.includes('same password') || text.includes('different from the old')) return 'Elige una contraseña distinta a la anterior.';
	if (text.includes('rate limit') || text.includes('too many') || text.includes('security purposes')) return 'Has hecho demasiados intentos. Espera unos minutos e inténtalo de nuevo.';
	if (text.includes('failed to fetch') || text.includes('network')) return 'No hay conexión. Revisa tu internet e inténtalo de nuevo.';
	if (text.includes('invalid email') || text.includes('unable to validate email')) return 'Revisa el formato del correo electrónico.';
	return fallback;
}

/** Friendly text for any thrown value: Supabase/network errors are translated, our own Spanish errors pass through. */
export function describeAuthError(error: unknown, fallback?: string): string {
	if (error instanceof Error) {
		const external = /^(Auth|Postgrest|Storage)/.test(error.name) || error instanceof TypeError;
		return external ? friendlyAuthError(error.message, fallback) : error.message;
	}
	return friendlyAuthError(undefined, fallback);
}
