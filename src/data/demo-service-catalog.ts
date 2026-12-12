/** Small local-only sample of the service catalog, used by demo sessions without Supabase. */
const svc = (
	id: string, category_id: string, name: string, subgroup: string | null, price_unit: string,
	requires_certification = false, allows_custom_description = false, sort_order = 0,
) => ({ id, category_id, name, subgroup, sort_order, price_unit, requires_certification, allows_custom_description });

export const demoServiceCatalog = {
	categories: [
		{ id: 'c-limpieza', slug: 'limpieza', name: 'Limpieza e higiene del hogar', sort_order: 1 },
		{ id: 'c-belleza', slug: 'belleza', name: 'Belleza y cuidado personal', sort_order: 2 },
		{ id: 'c-reparaciones', slug: 'reparaciones', name: 'Reparaciones menores del hogar', sort_order: 3 },
		{ id: 'c-mascotas', slug: 'mascotas', name: 'Cuidado de mascotas', sort_order: 4 },
	],
	services: [
		svc('s-limpieza-general', 'c-limpieza', 'Limpieza general (sesión por día)', null, 'm2', false, false, 1),
		svc('s-limpieza-obra', 'c-limpieza', 'Limpieza profunda post-obra', 'Limpieza profunda', 'm2', false, false, 2),
		svc('s-manicure-gel', 'c-belleza', 'Manicure y pedicure en gel', 'Manicure y pedicure', 'fixed', false, false, 1),
		svc('s-electrica-tomacorriente', 'c-reparaciones', 'Cambio de tomacorriente', 'Reparaciones eléctricas', 'fixed', true, false, 1),
		svc('s-plomeria-otros', 'c-reparaciones', 'Plomería: otros', 'Plomería', 'fixed', false, true, 2),
		svc('s-paseo', 'c-mascotas', 'Paseos y caminatas', 'Paseos', 'hour', false, false, 1),
		svc('s-pet-taxi', 'c-mascotas', 'Pet taxi', null, 'km', false, false, 2),
	],
};
