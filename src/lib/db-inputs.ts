import type { TablesInsert } from './database.types';

/**
 * The generated Insert types list server-filled columns as required. These are the
 * columns clients are actually granted to send; triggers fill and validate the rest.
 */
export type ServiceRequestInput = Pick<
	TablesInsert<'service_requests'>,
	'customer_id' | 'provider_user_id' | 'service_id' | 'description' | 'city' | 'country' | 'address' | 'scheduled_at' | 'time_slot'
>;
export type ReviewInput = Pick<TablesInsert<'reviews'>, 'request_id' | 'rating' | 'punctuality' | 'treatment' | 'comment'>;

/** supabase-js is typed from the full Insert type, so server-filled fields need a cast at the call site. */
export function asServerFilled<T extends object, R>(input: T): R {
	return input as unknown as R;
}
