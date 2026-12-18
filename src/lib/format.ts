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
