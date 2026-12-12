-- Profile email is copied from auth.users by the Auth trigger. Clients must not
-- overwrite it with an unverified address before syncing contacts to HubSpot.
revoke insert (email), update (email) on table public.profiles from authenticated;
