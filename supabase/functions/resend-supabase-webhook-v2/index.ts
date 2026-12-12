import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { Resend } from "npm:resend";

const supabaseAdmin = createClient(
	Deno.env.get("SUPABASE_URL")!,
	Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);
const resend = new Resend(Deno.env.get("RESEND_API_KEY")!);
const notifyEmail = Deno.env.get("NOTIFY_EMAIL")!;
const hubspotKey = Deno.env.get("HUBSPOT_SERVICE_KEY");
const signedUrlTtlSeconds = 48 * 60 * 60;

const corsHeaders = {
	"Access-Control-Allow-Origin": "*",
	"Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-aah-webhook-secret",
	"Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Row = Record<string, unknown>;

const text = (value: unknown): string => typeof value === "string" ? value.trim() : "";
const escapeHtml = (value: unknown): string => text(value)
	.replaceAll("&", "&amp;")
	.replaceAll("<", "&lt;")
	.replaceAll(">", "&gt;")
	.replaceAll('"', "&quot;")
	.replaceAll("'", "&#39;");

function json(body: Row, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { ...corsHeaders, "Content-Type": "application/json" },
	});
}

async function verifyProviderWebhookSecret(request: Request): Promise<boolean> {
	const candidate = request.headers.get("x-aah-webhook-secret");
	if (!candidate) return false;
	const { data, error } = await supabaseAdmin.rpc("verify_aah_provider_webhook_secret", {
		candidate_secret: candidate,
	});
	return !error && data === true;
}

async function getAuthenticatedUser(request: Request) {
	const token = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
	if (!token) return null;
	const { data, error } = await supabaseAdmin.auth.getUser(token);
	return error ? null : data.user;
}

function optionalProperty(properties: Record<string, string>, key: string, value: unknown) {
	const normalized = text(value);
	if (normalized) properties[key] = normalized;
}

async function hubspotUpsert(email: string, properties: Record<string, string>) {
	if (!hubspotKey) return { ok: false as const, reason: "HubSpot is not configured" };

	let response: Response | null = null;
	for (let attempt = 0; attempt < 3; attempt += 1) {
		response = await fetch("https://api.hubapi.com/crm/v3/objects/contacts/batch/upsert", {
			method: "POST",
			headers: {
				Authorization: `Bearer ${hubspotKey}`,
				"Content-Type": "application/json",
			},
			body: JSON.stringify({ inputs: [{ id: email, idProperty: "email", properties }] }),
		});
		if (response.ok || ![429, 500, 502, 503, 504].includes(response.status) || attempt === 2) break;
		await new Promise((resolve) => setTimeout(resolve, 500 * (attempt + 1)));
	}

	if (!response?.ok) return { ok: false as const, reason: `HubSpot returned HTTP ${response?.status ?? "no response"}` };
	try {
		const result = await response.json() as { results?: Array<{ id?: string }> };
		const contactId = text(result.results?.[0]?.id);
		return contactId ? { ok: true as const, contactId } : { ok: false as const, reason: "HubSpot returned no contact ID" };
	} catch {
		return { ok: false as const, reason: "HubSpot returned an unreadable response" };
	}
}

async function syncProviderApplication(record: Row) {
	const recordId = text(record.id);
	const email = text(record.email).toLowerCase();
	if (!recordId || !email) return { ok: false as const, reason: "Missing application ID or email" };

	const properties: Record<string, string> = { email };
	const nameParts = text(record.full_name).split(/\s+/).filter(Boolean);
	optionalProperty(properties, "firstname", nameParts.shift());
	optionalProperty(properties, "lastname", nameParts.join(" "));
	optionalProperty(properties, "phone", record.phone);
	optionalProperty(properties, "address", record.address);
	optionalProperty(properties, "city", record.city);
	optionalProperty(properties, "country", record.country);
	optionalProperty(properties, "zip", record.postal_code);
	optionalProperty(properties, "provider_application_id", record.id);
	optionalProperty(properties, "provider_service", record.service);
	optionalProperty(properties, "provider_availability", Array.isArray(record.availability)
		? record.availability.filter((item) => typeof item === "string").join(", ")
		: record.availability);

	const experience = text(record.experience_years);
	if (/^\d+(?:\.\d+)?$/.test(experience)) properties.provider_experience_years = experience;
	const status = text(record.status).toLowerCase().replace(/[ -]+/g, "_");
	const statusNames: Record<string, string> = {
		pending: "Received",
		received: "Received",
		under_review: "Under review",
		approved: "Approved",
		rejected: "Rejected",
	};
	properties.provider_application_status = statusNames[status] ?? "Received";

	const result = await hubspotUpsert(email, properties);
	const syncState = result.ok
		? {
			hubspot_contact_id: result.contactId,
			hubspot_synced_at: new Date().toISOString(),
			hubspot_sync_status: "synced",
			hubspot_sync_error: null,
		}
		: { hubspot_sync_status: "failed", hubspot_sync_error: result.reason };
	const { error } = await supabaseAdmin.from("provider_applications").update(syncState).eq("id", recordId);
	if (error) console.error("Could not persist provider sync state:", error.code);
	return result;
}

async function syncCustomerProfile(userId: string) {
	const { data: profile, error } = await supabaseAdmin
		.from("profiles")
		.select("id, role, full_name, email, phone, country, city")
		.eq("id", userId)
		.maybeSingle();
	if (error || !profile) return { ok: false as const, reason: "Customer profile was not found" };
	if (profile.role !== "customer") return { ok: false as const, reason: "Only customer profiles are synced by this action" };

	const email = text(profile.email).toLowerCase();
	if (!email) return { ok: false as const, reason: "Customer profile has no email address" };
	const nameParts = text(profile.full_name).split(/\s+/).filter(Boolean);
	const properties: Record<string, string> = { email };
	optionalProperty(properties, "firstname", nameParts.shift());
	optionalProperty(properties, "lastname", nameParts.join(" "));
	optionalProperty(properties, "phone", profile.phone);
	optionalProperty(properties, "country", profile.country);
	optionalProperty(properties, "city", profile.city);

	const result = await hubspotUpsert(email, properties);
	const syncState = result.ok
		? {
			hubspot_contact_id: result.contactId,
			hubspot_synced_at: new Date().toISOString(),
			hubspot_sync_status: "synced",
			hubspot_sync_error: null,
		}
		: { hubspot_sync_status: "failed", hubspot_sync_error: result.reason };
	const { error: updateError } = await supabaseAdmin.from("profiles").update(syncState).eq("id", userId);
	if (updateError) console.error("Could not persist customer sync state:", updateError.code);
	return result;
}

async function getSignedDocumentLinks(record: Row): Promise<string[]> {
	const documents = Array.isArray(record.documents) ? record.documents as Row[] : [];
	const references = [
		...(typeof record.id_document_path === "string" && record.id_document_path.trim()
			? [{ label: "DNI / Pasaporte", path: record.id_document_path.trim() }]
			: []),
		...documents
			.filter((document) => document.type === "file" && typeof document.path === "string" && document.path.trim())
			.map((document) => ({ label: text(document.label), path: text(document.path) })),
	];

	const signedLinks: string[] = [];
	for (const reference of references) {
		const { data, error } = await supabaseAdmin.storage
			.from("provider-documents")
			.createSignedUrl(reference.path, signedUrlTtlSeconds);
		if (!error && data) {
			signedLinks.push(`<li><a href="${escapeHtml(data.signedUrl)}">${escapeHtml(reference.label)}</a></li>`);
		}
	}
	return signedLinks;
}

async function sendProviderNotification(record: Row) {
	const documents = Array.isArray(record.documents) ? record.documents as Row[] : [];
	const textFields = documents
		.filter((document) => document.type === "text")
		.map((document) => `<p><strong>${escapeHtml(document.label)}:</strong> ${escapeHtml(document.value)}</p>`)
		.join("");
	const availability = Array.isArray(record.availability)
		? record.availability.map(escapeHtml).join(", ")
		: "";
	const signedLinks = await getSignedDocumentLinks(record);
	const fullName = escapeHtml(record.full_name);
	const service = escapeHtml(record.service);
	const { data, error } = await resend.emails.send({
		from: "All At Home <notificaciones@allathome.app>",
		to: notifyEmail,
		subject: `Nueva solicitud: ${text(record.full_name)} (${text(record.service)})`,
		html: `
			<h2>Nueva solicitud de proveedor — ${service}</h2>
			<p><strong>Nombre:</strong> ${fullName}</p>
			<p><strong>Email:</strong> ${escapeHtml(record.email)}</p>
			<p><strong>Teléfono:</strong> ${escapeHtml(record.phone)}</p>
			<p><strong>Ciudad:</strong> ${escapeHtml(record.city || "No especificada")}</p>
			<p><strong>Dirección:</strong> ${escapeHtml(record.address)}, CP ${escapeHtml(record.postal_code)}</p>
			<p><strong>DNI/Pasaporte N.:</strong> ${escapeHtml(record.id_number)}</p>
			<p><strong>Experiencia:</strong> ${escapeHtml(record.experience_years)}</p>
			<p><strong>Disponibilidad:</strong> ${availability}</p>
			${textFields}
			<p><strong>Documentos (enlaces válidos por 48 h):</strong></p>
			<ul>${signedLinks.join("")}</ul>
		`,
	});
	return error ? { ok: false as const } : { ok: true as const, emailId: data?.id };
}

Deno.serve(async (request) => {
	if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
	if (request.method !== "POST") return json({ ok: false, error: "Method not allowed" }, 405);

	try {
		const payload = await request.json() as Row;
		const source = text(payload.source);

		if (source === "provider_application") {
			if (!await verifyProviderWebhookSecret(request)) return json({ ok: false, error: "Unauthorized" }, 401);
			if (!payload.record || typeof payload.record !== "object") return json({ ok: false, error: "Missing application record" }, 400);
			const record = payload.record as Row;
			const [emailResult, hubspotResult] = await Promise.all([
				sendProviderNotification(record),
				syncProviderApplication(record),
			]);
			return json({
				ok: emailResult.ok,
				email_sent: emailResult.ok,
				hubspot_synced: hubspotResult.ok,
			}, emailResult.ok ? 200 : 500);
		}

		if (source === "customer_profile") {
			const user = await getAuthenticatedUser(request);
			if (!user) return json({ ok: false, error: "Unauthorized" }, 401);
			const result = await syncCustomerProfile(user.id);
			return json({ ok: result.ok, hubspot_synced: result.ok }, result.ok ? 200 : 502);
		}

		return json({ ok: false, error: "Unsupported sync source" }, 400);
	} catch (error) {
		console.error("All At Home webhook failed:", error instanceof Error ? error.name : "unknown");
		return json({ ok: false, error: "Webhook processing failed" }, 500);
	}
});
