import type { DemoUser } from './demo-auth';

export const demoPassword = 'demo1234';

export const demoAccounts: Record<string, DemoUser> = {
	'cliente@allathome.test': {
		id: 'demo-customer',
		email: 'cliente@allathome.test',
		user_metadata: {
			full_name: 'Camila Demo',
			intended_role: 'customer',
			country: 'Argentina',
			city: 'Córdoba',
			onboarding_completed: true,
		},
	},
	'profesional@allathome.test': {
		id: 'demo-provider-lucia',
		email: 'profesional@allathome.test',
		user_metadata: {
			full_name: 'Lucía Demo',
			intended_role: 'provider',
			phone: '+58 412 555 0101',
			country: 'Venezuela',
			city: 'Caracas',
			address: 'Av. Demo 123',
			postal_code: '1010',
			id_number: 'DEMO-0001',
			availability: ['Mañana', 'Tarde'],
			primary_service: 'Limpieza e higiene del hogar',
			experience: '5 años',
			onboarding_completed: false,
		},
	},
	'mateo@allathome.test': {
		id: 'demo-provider-mateo',
		email: 'mateo@allathome.test',
		user_metadata: {
			full_name: 'Mateo Demo',
			intended_role: 'provider',
			phone: '+54 351 555 0102',
			country: 'Argentina',
			city: 'Córdoba',
			address: 'Calle Demo 456',
			postal_code: '5000',
			id_number: 'DEMO-0002',
			availability: ['Tarde', 'Noche'],
			primary_service: 'Reparaciones menores del hogar',
			experience: '8 años',
			onboarding_completed: false,
		},
	},
};
