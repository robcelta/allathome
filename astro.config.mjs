// @ts-check
import { defineConfig } from 'astro/config';

// https://astro.build/config
export default defineConfig({
	// La raíz va directo al login; login.astro ya manda a /app/ si hay sesión.
	redirects: {
		'/': '/login/',
	},
});
