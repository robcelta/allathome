import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import type { Database } from './database.types';

let supabaseClient: SupabaseClient<Database> | null | undefined;

/** Browser client using only the public anon/publishable key. Never put a service-role key here. */
export function getSupabaseClient(): SupabaseClient<Database> | null {
	if (supabaseClient !== undefined) return supabaseClient;

	const url = import.meta.env.PUBLIC_SUPABASE_URL;
	const anonKey = import.meta.env.PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? import.meta.env.PUBLIC_SUPABASE_ANON_KEY;

	if (!url || !anonKey) {
		supabaseClient = null;
		return supabaseClient;
	}

	supabaseClient = createClient<Database>(url, anonKey, {
		auth: {
			persistSession: true,
			autoRefreshToken: true,
			detectSessionInUrl: true,
		},
	});

	return supabaseClient;
}
