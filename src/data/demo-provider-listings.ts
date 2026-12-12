export const demoProviderListings = [
	{
		application_id: 'demo-provider-cleaning',
		provider_user_id: 'demo-provider-lucia',
		display_name: 'Lucía Demo',
		service: 'Limpieza e higiene del hogar',
		city: 'Caracas',
		country: 'Venezuela',
		experience_years: '5 años',
		availability: ['Mañana', 'Tarde', 'Fines de semana'],
		published_at: '2026-11-20T12:00:00.000Z',
		isDemo: true,
		projectExamples: [
			{ title: 'Limpieza profunda', description: 'Puesta a punto de un apartamento antes de una mudanza.' },
			{ title: 'Organización del hogar', description: 'Limpieza y organización de cocina y áreas comunes.' },
		],
	},
	{
		application_id: 'demo-provider-electrician',
		provider_user_id: 'demo-provider-mateo',
		display_name: 'Mateo Demo',
		service: 'Reparaciones menores del hogar',
		city: 'Córdoba',
		country: 'Argentina',
		experience_years: '8 años',
		availability: ['Tarde', 'Noche'],
		published_at: '2026-11-19T12:00:00.000Z',
		isDemo: true,
		projectExamples: [
			{ title: 'Instalación de luminarias', description: 'Reemplazo y montaje de iluminación interior.' },
			{ title: 'Revisión preventiva', description: 'Chequeo de tablero y puntos de conexión del hogar.' },
		],
	},
] as const;
